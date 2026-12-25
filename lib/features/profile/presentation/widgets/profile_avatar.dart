import 'package:cached_network_image/cached_network_image.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/utils/url_utils.dart';
import '../bloc/profile_cubit.dart';
import 'profile_failure_text.dart';

/// A user's photo, or their initials when they have none, hide it, or it does
/// not load.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.avatarUrl,
    required this.name,
    required this.radius,
  });

  final String avatarUrl;
  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final url = UrlUtils.resolveMediaUrl(avatarUrl);
    final initials = initialsOf(name);
    return CircleAvatar(
      radius: radius,
      backgroundColor: Colors.grey[200],
      foregroundImage: url.isEmpty ? null : CachedNetworkImageProvider(url),
      onForegroundImageError: url.isEmpty
          ? null
          : (error, _) => debugPrint('[ProfileAvatar] $error'),
      child: initials.isEmpty
          ? Icon(Icons.person, size: radius, color: Colors.grey[600])
          : Text(
              initials,
              style: TextStyle(
                fontSize: radius * 0.6,
                fontWeight: FontWeight.w600,
                color: Colors.grey[700],
              ),
            ),
    );
  }
}

/// The first letters of the first two words of [name].
String initialsOf(String name) => name
    .trim()
    .split(RegExp(r'\s+'))
    .where((word) => word.isNotEmpty)
    .take(2)
    .map((word) => word.characters.first.toUpperCase())
    .join();

enum _PhotoAction { camera, gallery, remove }

/// The signed-in user's photo with the camera badge that changes it.
class EditableProfileAvatar extends StatelessWidget {
  const EditableProfileAvatar({
    super.key,
    required this.radius,
    this.badgeIconSize = 14,
  });

  final double radius;
  final double badgeIconSize;

  Future<void> _changePhoto(
    BuildContext context, {
    required bool hasPhoto,
  }) async {
    final cubit = context.read<ProfileCubit>();
    final action = await showModalBottomSheet<_PhotoAction>(
      context: context,
      backgroundColor: Colors.white,
      builder: (_) => _PhotoActionsSheet(hasPhoto: hasPhoto),
    );
    if (action == null || !context.mounted) return;

    final Failure? failure;
    if (action == _PhotoAction.remove) {
      failure = await cubit.removeAvatar();
    } else {
      final XFile? photo;
      try {
        photo = await ImagePicker().pickImage(
          source: action == _PhotoAction.camera
              ? ImageSource.camera
              : ImageSource.gallery,
          maxWidth: 1024,
          maxHeight: 1024,
          imageQuality: 85,
          requestFullMetadata: false,
        );
      } on PlatformException catch (e) {
        debugPrint('[EditableProfileAvatar] Picker failed: $e');
        if (!context.mounted) return;
        showProfileMessage(context, 'profile_error_photo_open'.tr());
        return;
      }
      if (photo == null) return;
      failure = await cubit.uploadAvatar(photo.path);
    }
    if (failure == null || !context.mounted) return;
    showProfileMessage(context, photoFailureText(failure));
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ProfileCubit, ProfileState>(
      builder: (context, state) {
        final profile = state.profile;
        final avatarUrl = profile?.avatarUrl ?? '';
        return Semantics(
          button: true,
          label: 'profile_photo_title'.tr(),
          child: GestureDetector(
            onTap: profile == null || state.uploadingAvatar
                ? null
                : () => _changePhoto(context, hasPhoto: avatarUrl.isNotEmpty),
            child: Stack(
              children: [
                ProfileAvatar(
                  avatarUrl: avatarUrl,
                  name: profile?.chosenName ?? '',
                  radius: radius,
                ),
                if (state.uploadingAvatar)
                  Positioned.fill(
                    child: Container(
                      decoration: const BoxDecoration(
                        color: Colors.black38,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: const CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.5,
                      ),
                    ),
                  ),
                PositionedDirectional(
                  bottom: 0,
                  end: 0,
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: const Color(0xFF4CAF50),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: Icon(
                      Icons.camera_alt,
                      color: Colors.white,
                      size: badgeIconSize,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PhotoActionsSheet extends StatelessWidget {
  const _PhotoActionsSheet({required this.hasPhoto});

  final bool hasPhoto;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _tile(
            context,
            _PhotoAction.camera,
            Icons.camera_alt_outlined,
            'profile_photo_camera'.tr(),
          ),
          _tile(
            context,
            _PhotoAction.gallery,
            Icons.photo_library_outlined,
            'profile_photo_gallery'.tr(),
          ),
          if (hasPhoto)
            _tile(
              context,
              _PhotoAction.remove,
              Icons.delete_outline,
              'profile_photo_remove'.tr(),
              color: Colors.red,
            ),
        ],
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    _PhotoAction action,
    IconData icon,
    String label, {
    Color color = Colors.black87,
  }) => ListTile(
    leading: Icon(icon, color: color),
    title: Text(label, style: TextStyle(color: color)),
    onTap: () => Navigator.of(context).pop(action),
  );
}
