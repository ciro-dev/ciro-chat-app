import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../domain/entities/user_profile.dart';
import '../bloc/profile_cubit.dart';
import 'profile_avatar.dart';
import 'profile_failure_text.dart';

/// Photo, name, bio and Ciro ID of the signed-in user, at the top of the
/// profile screen.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ProfileCubit, ProfileState>(
      builder: (context, state) {
        final profile = state.profile;
        if (profile == null) {
          final failure = state.loadFailure;
          return failure == null || state.loading
              ? const ProfileLoading()
              : ProfileLoadError(
                  failure: failure,
                  onRetry: context.read<ProfileCubit>().load,
                );
        }
        return Row(
          children: [
            const EditableProfileAvatar(radius: 40),
            const SizedBox(width: 16),
            Expanded(child: _Details(profile: profile)),
            IconButton(
              icon: const Icon(
                Icons.edit_outlined,
                color: Colors.black87,
                size: 28,
              ),
              onPressed: () => context.push(AppRouterName.profileInfo),
            ),
          ],
        );
      },
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    final name = profile.chosenName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name.isEmpty ? 'profile_name_unset'.tr() : name,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: name.isEmpty ? Colors.grey[600] : Colors.black87,
          ),
        ),
        if (profile.bio.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            profile.bio,
            style: TextStyle(fontSize: 14, color: Colors.grey[600]),
          ),
        ],
        const SizedBox(height: 4),
        if (profile.ciroId.isEmpty)
          GestureDetector(
            onTap: () => context.push(AppRouterName.profileInfo),
            child: Text(
              'profile_ciro_id_add'.tr(),
              style: const TextStyle(fontSize: 12, color: Color(0xFF4CAF50)),
            ),
          )
        else
          CiroIdLine(ciroId: profile.ciroId),
      ],
    );
  }
}

/// "Ciro ID: …" that copies the ID on tap.
class CiroIdLine extends StatelessWidget {
  const CiroIdLine({super.key, required this.ciroId});

  final String ciroId;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        Clipboard.setData(ClipboardData(text: ciroId));
        showProfileMessage(context, 'profile_copied'.tr());
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'profile_ciro_id'.tr(),
            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
          ),
          Flexible(
            child: Text(
              ciroId,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF4CAF50),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 4),
          Icon(Icons.copy_outlined, size: 14, color: Colors.grey[600]),
        ],
      ),
    );
  }
}
