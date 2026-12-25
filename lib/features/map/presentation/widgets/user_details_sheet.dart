import 'package:cached_network_image/cached_network_image.dart';
import 'package:ciro_chat_app/core/routing/app_router.dart';
import 'package:ciro_chat_app/core/theme/app_colors.dart';
import 'package:ciro_chat_app/core/theme/app_typography.dart';
import 'package:ciro_chat_app/core/utils/url_utils.dart';
import 'package:ciro_chat_app/features/call_history/presentation/widgets/call_actions.dart';
import 'package:ciro_chat_app/features/chat/presentation/bloc/chat_cubit.dart';
import 'package:ciro_chat_app/features/map/domain/entities/map_user.dart';
import 'package:ciro_chat_app/features/map/presentation/bloc/map_cubit.dart';
import 'package:ciro_chat_app/features/map/presentation/utils/map_color_utils.dart';
import 'package:ciro_chat_app/features/moderation/domain/entities/report_target.dart';
import 'package:ciro_chat_app/features/moderation/presentation/widgets/block_person.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

class UserDetailsSheet extends StatefulWidget {
  const UserDetailsSheet({super.key, required this.user});

  final MapUser user;

  @override
  State<UserDetailsSheet> createState() => _UserDetailsSheetState();
}

class _UserDetailsSheetState extends State<UserDetailsSheet> {
  bool _openingChat = false;
  bool _chatFailed = false;

  MapUser get user => widget.user;
  String get _resolvedAvatarUrl => UrlUtils.resolveMediaUrl(user.avatarUrl);

  Future<void> _message() async {
    setState(() {
      _openingChat = true;
      _chatFailed = false;
    });
    final chat = await context.read<ChatCubit>().resolvePrivateRoom(user.id);
    if (!mounted) return;
    if (chat == null) {
      setState(() {
        _openingChat = false;
        _chatFailed = true;
      });
      return;
    }
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    router.push(AppRouterName.chatRoom, extra: chat).ignore();
  }

  void _call(String phone) {
    callNumber(
      context,
      phone: phone,
      name: user.name,
      avatarUrl: user.avatarUrl ?? '',
      isVideo: false,
    );
    Navigator.of(context).pop();
  }

  Future<void> _more() async {
    final map = context.read<MapCubit>();
    final blocked = await showModerationSheet(
      context,
      target: ReportTarget.user(user.id),
      userId: user.id,
      name: user.name,
    );
    if (!blocked) return;
    if (mounted) Navigator.of(context).pop();
    // The server does not send a blocked person any more.
    await map.retry();
  }

  String _lastUpdatedLabel() {
    final diff = DateTime.now().difference(user.lastUpdatedAt);
    if (diff.inMinutes < 1) return 'map_updated_now'.tr();
    if (diff.inMinutes < 60)
      return 'map_updated_minutes'.tr(args: ['${diff.inMinutes}']);
    if (diff.inHours < 24)
      return 'map_updated_hours'.tr(args: ['${diff.inHours}']);
    return 'map_updated_days'.tr(args: ['${diff.inDays}']);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: const Color(0xFFDDDDDD),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Avatar with online dot
              Stack(
                children: [
                  CircleAvatar(
                    radius: 36,
                    backgroundColor: MapColorUtils.forId(user.id),
                    backgroundImage: _resolvedAvatarUrl.isNotEmpty
                        ? CachedNetworkImageProvider(_resolvedAvatarUrl)
                        : null,
                    child: _resolvedAvatarUrl.isEmpty
                        ? Text(
                            user.initial,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                            ),
                          )
                        : null,
                  ),
                  if (user.isOnline)
                    Positioned(
                      bottom: 2,
                      right: 2,
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 14),
              // User info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.name,
                      style: AppTypography.subtitle1.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      (user.isOnline
                              ? 'map_online'
                              : 'map_filter_status_offline')
                          .tr(),
                      style: AppTypography.body2.copyWith(
                        color: user.isOnline
                            ? AppColors.primary
                            : AppColors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _lastUpdatedLabel(),
                      style: AppTypography.caption.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (!user.isCurrentUser) ...[
                const SizedBox(width: 10),
                // Action buttons
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _ActionButton(
                      icon: Icons.message_outlined,
                      label: 'map_messaging'.tr(),
                      onTap: _openingChat ? null : _message,
                    ),
                    // The server sends the number of contacts only.
                    if (user.phoneNumber case final phone?) ...[
                      const SizedBox(height: 8),
                      _ActionButton(
                        icon: Icons.call_outlined,
                        label: 'map_call'.tr(),
                        onTap: () => _call(phone),
                      ),
                    ],
                  ],
                ),
                IconButton(
                  icon: const Icon(
                    Icons.more_vert,
                    color: AppColors.textSecondary,
                  ),
                  tooltip: 'moderation.more'.tr(),
                  onPressed: _more,
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          if (_openingChat)
            const LinearProgressIndicator(color: AppColors.primary),
          if (_chatFailed)
            Text(
              'profile_user_chat_failed'.tr(),
              style: AppTypography.body2.copyWith(color: AppColors.error),
            ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.primaryLight,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: AppColors.primary),
            const SizedBox(width: 6),
            Text(
              label,
              style: AppTypography.caption.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
