import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../bloc/chat_cubit.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:ciro_chat_app/core/helpers/responsive.dart';
import 'package:ciro_chat_app/core/utils/url_utils.dart';
import 'package:ciro_chat_app/features/moderation/domain/entities/report_target.dart';
import 'package:ciro_chat_app/features/moderation/presentation/widgets/block_person.dart';
import 'package:ciro_chat_app/features/moderation/presentation/widgets/report_sheet.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_constants.dart';
import '../../domain/entities/chat_session.dart';
import '../widgets/shared_media_preview.dart';
import '../../../video_call/presentation/bloc/call_cubit.dart';

/// The person of a private chat: call them, see what was shared, and report
/// or block them.
class ChatInfoScreen extends StatelessWidget {
  final ChatSession chatData;

  const ChatInfoScreen({super.key, required this.chatData});

  @override
  Widget build(BuildContext context) {
    final userId = chatData.contactUserId;
    final isBlocked = context.select<ChatCubit, bool>(
      (chat) => chat.isUserBlocked(userId),
    );
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        centerTitle: true,
        title: Text(
          'chat.info'.tr(),
          style: AppTypography.subtitle1.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back,
            color: AppColors.textPrimary,
            size: 24.resW,
          ),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppConstants.spacingMd.resW,
          AppConstants.spacingMd.resH,
          AppConstants.spacingMd.resW,
          40.resH,
        ),
        child: Column(
          children: [
            _buildProfileHeader(),
            SizedBox(height: AppConstants.spacingLg.resH),
            _buildQuickActions(context, canCall: !isBlocked),
            SizedBox(height: AppConstants.spacingMd.resH),
            SharedMediaPreview(roomId: chatData.id),
            // Only missing in a chat saved by an old version, until the next
            // start of the app.
            if (userId.isNotEmpty) ...[
              SizedBox(height: AppConstants.spacingMd.resH),
              _buildModeration(context, userId, isBlocked: isBlocked),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildProfileHeader() {
    // Generate initials for fallback
    final name = chatData.name.isNotEmpty ? chatData.name : 'Unknown';
    final initials = name.length >= 2
        ? name.substring(0, 2).toUpperCase()
        : name[0].toUpperCase();

    return Column(
      children: [
        Stack(
          alignment: Alignment.bottomRight,
          children: [
            CircleAvatar(
              radius: 46.resR,
              backgroundColor: AppColors.primary,
              backgroundImage: chatData.avatarUrl.isNotEmpty
                  ? CachedNetworkImageProvider(
                      UrlUtils.resolveMediaUrl(chatData.avatarUrl),
                    )
                  : null,
              child: chatData.avatarUrl.isEmpty
                  ? Text(
                      initials,
                      style: AppTypography.headline1.copyWith(
                        color: AppColors.surface,
                        fontSize: 32,
                        fontWeight: FontWeight.w500,
                      ),
                    )
                  : null,
            ),
            // Online status indicator
            if (chatData.isOnline)
              Container(
                width: 20.resW,
                height: 20.resW,
                decoration: BoxDecoration(
                  color: AppColors.info,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.background,
                    width: 3.resW,
                  ),
                ),
              ),
          ],
        ),
        SizedBox(height: AppConstants.spacingMd.resH),
        Text(
          name,
          textAlign: TextAlign.center,
          style: AppTypography.headline3.copyWith(
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
            fontSize: 22,
          ),
        ),
        SizedBox(height: AppConstants.spacingXs.resH),
        Text(
          chatData.phoneNumber,
          textDirection: TextDirection.ltr,
          style: AppTypography.body2.copyWith(
            color: AppColors.textSecondary,
            fontSize: 15,
          ),
        ),
      ],
    );
  }

  Widget _buildQuickActions(BuildContext context, {required bool canCall}) {
    void call({required bool isVideo}) =>
        context.read<CallCubit>().initiateCall(
          targetUserId: chatData.phoneNumber,
          targetName: chatData.name,
          targetAvatarUrl: chatData.avatarUrl,
          isVideo: isVideo,
        );

    return Row(
      children: [
        _buildQuickActionCard(Icons.search, 'chat.search', () {
          Navigator.pop(context, 'search');
        }),
        if (canCall) ...[
          SizedBox(width: AppConstants.spacingMd.resW * 0.75),
          _buildQuickActionCard(
            Icons.videocam_outlined,
            'chat.video_call',
            () => call(isVideo: true),
          ),
          SizedBox(width: AppConstants.spacingMd.resW * 0.75),
          _buildQuickActionCard(
            Icons.call_outlined,
            'chat.voice_call',
            () => call(isVideo: false),
          ),
        ],
      ],
    );
  }

  Widget _buildQuickActionCard(
    IconData icon,
    String labelKey,
    VoidCallback onTap,
  ) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppConstants.radiusMd.resR),
        child: Container(
          padding: EdgeInsets.symmetric(vertical: 14.resH),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppConstants.radiusMd.resR),
            boxShadow: [
              BoxShadow(
                color: AppColors.textPrimary.withOpacity(0.03),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            children: [
              Icon(icon, color: AppColors.primary, size: 26.resW),
              SizedBox(height: AppConstants.spacingSm.resH),
              Text(
                labelKey.tr(),
                style: AppTypography.caption.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModeration(
    BuildContext context,
    String userId, {
    required bool isBlocked,
  }) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppConstants.radiusMd),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          DangerTile(
            icon: Icons.block,
            label: (isBlocked ? 'moderation.unblock' : 'moderation.block').tr(),
            onTap: () => isBlocked
                ? unblockPerson(context, userId)
                : blockPerson(context, userId: userId, name: chatData.name),
          ),
          DangerTile(
            icon: Icons.flag_outlined,
            label: 'moderation.report'.tr(),
            onTap: () => showReportSheet(context, ReportTarget.user(userId)),
          ),
        ],
      ),
    );
  }
}
