import 'package:ciro_chat_app/core/theme/app_colors.dart';
import 'package:ciro_chat_app/core/theme/app_constants.dart';
import 'package:ciro_chat_app/core/theme/app_typography.dart';
import 'package:ciro_chat_app/features/status/domain/entities/status_content_type.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

/// Asks what the new status is made of. Photos and videos come from the photo
/// picker of the phone, which needs no access to the whole library.
class AddStatusBottomSheet extends StatelessWidget {
  final VoidCallback onCameraTap;
  final void Function(XFile file, bool isVideo) onGalleryItemTap;
  final ValueChanged<StatusContentType> onCategoryTap;

  const AddStatusBottomSheet({
    super.key,
    required this.onCameraTap,
    required this.onGalleryItemTap,
    required this.onCategoryTap,
  });

  Future<void> _pickFromGallery(BuildContext context) async {
    try {
      // Full metadata makes iOS ask for access to the photo library.
      final file = await ImagePicker().pickMedia(requestFullMetadata: false);
      if (file == null || !context.mounted) return;
      onGalleryItemTap(file, isVideoFile(file));
    } catch (e) {
      debugPrint('[AddStatusBottomSheet] picker failed: $e');
      if (!context.mounted) return;
      // The sheet would hide the message.
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(content: Text('status_create.pick_failed'.tr())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'status_create.title'.tr(),
                    style: AppTypography.subtitle1.copyWith(
                      color: Colors.black,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.black54),
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: AppConstants.spacingMd),
            Row(
              spacing: AppConstants.spacingSm,
              children: [
                _Source(
                  icon: Icons.photo_library_outlined,
                  label: 'status_create.gallery'.tr(),
                  onTap: () => _pickFromGallery(context),
                ),
                _Source(
                  icon: Icons.camera_alt_outlined,
                  label: 'status_create.camera'.tr(),
                  onTap: onCameraTap,
                ),
                _Source(
                  icon: Icons.edit_outlined,
                  label: 'status_create.text'.tr(),
                  onTap: () => onCategoryTap(StatusContentType.text),
                ),
                _Source(
                  icon: Icons.mic_none,
                  label: 'status_create.voice'.tr(),
                  onTap: () => onCategoryTap(StatusContentType.voice),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Whether the picked [file] is a video. Phones do not always give a type, so
/// the file ending decides then.
@visibleForTesting
bool isVideoFile(XFile file) {
  final type = file.mimeType;
  if (type != null) return type.startsWith('video/');
  const endings = ['.mp4', '.mov', '.m4v', '.3gp', '.webm', '.mkv', '.avi'];
  return endings.any(file.path.toLowerCase().endsWith);
}

class _Source extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _Source({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppConstants.spacingXs,
            vertical: AppConstants.spacingMd,
          ),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: Colors.grey.shade300, width: 1.5),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: AppConstants.spacingXs,
            children: [
              Icon(icon, size: 28, color: Colors.green),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 14,
                    color: Colors.black54,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
