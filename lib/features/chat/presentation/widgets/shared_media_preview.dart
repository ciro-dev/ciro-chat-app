import 'package:cached_network_image/cached_network_image.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ciro_chat_app/core/theme/app_colors.dart';
import 'package:ciro_chat_app/core/theme/app_constants.dart';
import 'package:ciro_chat_app/core/theme/app_typography.dart';
import 'package:ciro_chat_app/core/utils/url_utils.dart';
import 'package:ciro_chat_app/features/chat/domain/entities/message.dart';
import 'package:ciro_chat_app/features/chat/presentation/bloc/chat_cubit.dart';
import 'package:ciro_chat_app/features/chat/presentation/pages/shared_media_screen.dart';
import 'package:ciro_chat_app/features/chat/presentation/widgets/media_gallery_viewer.dart';

/// The photos and videos of a chat in one row, and the way to everything
/// that was shared in it. Both info pages show it.
class SharedMediaPreview extends StatefulWidget {
  const SharedMediaPreview({super.key, required this.roomId});

  final String roomId;

  @override
  State<SharedMediaPreview> createState() => _SharedMediaPreviewState();
}

class _SharedMediaPreviewState extends State<SharedMediaPreview> {
  /// Read once: the pages build again with every change of the chat list.
  late final _media = context.read<ChatCubit>().getSharedMedia(widget.roomId);

  void _open(Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppConstants.radiusMd),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            title: Text('chat.media'.tr(), style: AppTypography.body2),
            trailing: const Icon(
              Icons.chevron_right,
              color: AppColors.textSecondary,
            ),
            onTap: () => _open(SharedMediaScreen(roomId: widget.roomId)),
          ),
          SizedBox(
            height: 90,
            child: FutureBuilder<List<Message>>(
              future: _media,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CupertinoActivityIndicator());
                }
                final media = snapshot.data ?? const <Message>[];
                if (media.isEmpty) {
                  return Center(
                    child: Text(
                      'chat.media_empty'.tr(),
                      style: AppTypography.body2,
                    ),
                  );
                }
                return ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppConstants.spacingMd,
                  ),
                  itemCount: media.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(width: AppConstants.spacingSm),
                  itemBuilder: (context, index) => ClipRRect(
                    borderRadius: BorderRadius.circular(AppConstants.radiusSm),
                    child: SizedBox.square(
                      dimension: 90,
                      child: SharedMediaThumbnail(
                        message: media[index],
                        onTap: () => _open(
                          MediaGalleryViewer(
                            mediaMessages: media,
                            initialIndex: index,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: AppConstants.spacingMd),
        ],
      ),
    );
  }
}

/// A shared photo, or the first picture of a shared video.
class SharedMediaThumbnail extends StatelessWidget {
  const SharedMediaThumbnail({
    super.key,
    required this.message,
    required this.onTap,
  });

  final Message message;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isVideo = message.type == MessageType.video;
    final thumbnail = message.metadata?['thumbnailUrl'];
    final url = !isVideo
        ? message.resolvedFileUrl
        : UrlUtils.resolveMediaUrl(thumbnail is String ? thumbnail : '');

    return GestureDetector(
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (url.isEmpty)
            const ColoredBox(color: AppColors.divider)
          else
            CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              placeholder: (_, _) =>
                  const ColoredBox(color: AppColors.surfaceVariant),
              errorWidget: (_, _, _) => const ColoredBox(
                color: AppColors.surfaceVariant,
                child: Icon(Icons.broken_image, color: AppColors.textHint),
              ),
            ),
          if (isVideo)
            const Center(
              child: Icon(
                Icons.play_circle_fill,
                color: Colors.white,
                size: 28,
              ),
            ),
        ],
      ),
    );
  }
}
