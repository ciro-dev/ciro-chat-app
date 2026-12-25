import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/core/theme/app_colors.dart';
import 'package:ciro_chat_app/core/theme/app_constants.dart';
import 'package:ciro_chat_app/core/theme/app_typography.dart';
import 'package:ciro_chat_app/features/chat/presentation/bloc/chat_cubit.dart';
import 'package:ciro_chat_app/features/moderation/domain/entities/report_target.dart';
import 'package:ciro_chat_app/features/moderation/presentation/widgets/report_sheet.dart';
import 'package:ciro_chat_app/features/reels/presentation/bloc/reels_feed_bloc.dart';
import 'package:ciro_chat_app/features/status/presentation/bloc/status_cubit.dart';

/// Asks first, then blocks the person everywhere. Their statuses and reels
/// also leave this phone at once, as App Store rule 1.2 wants. Returns
/// whether the person is blocked now.
Future<bool> blockPerson(
  BuildContext context, {
  required String userId,
  required String name,
}) async {
  final chat = context.read<ChatCubit>();
  final statuses = context.read<StatusCubit>();
  final shownName = name.isEmpty ? 'moderation.this_person'.tr() : name;

  final report = await showDialog<bool>(
    context: context,
    builder: (context) => _BlockDialog(name: shownName),
  );
  if (report == null) return false;

  final blocked = await chat.blockUser(userId);
  if (blocked) {
    getIt<ReelsFeedBloc>().add(ReelsCreatorBlocked(userId));
    statuses.loadRecentStatuses().ignore();
  }
  if (!context.mounted) return blocked;
  _show(
    context,
    blocked
        ? 'moderation.blocked'.tr(namedArgs: {'name': shownName})
        : 'moderation.failed'.tr(),
  );
  if (blocked && report) {
    await showReportSheet(context, ReportTarget.user(userId));
  }
  return blocked;
}

/// Lets a blocked person write and call again. Returns whether it worked.
Future<bool> unblockPerson(BuildContext context, String userId) async {
  final unblocked = await context.read<ChatCubit>().unblockUser(userId);
  if (context.mounted) {
    _show(
      context,
      (unblocked ? 'moderation.unblocked' : 'moderation.failed').tr(),
    );
  }
  return unblocked;
}

/// "Report" and "Block" for something of another person: a status, a comment,
/// a profile. Returns whether the person is blocked now, so that the caller
/// can close the page that shows them.
Future<bool> showModerationSheet(
  BuildContext context, {
  required ReportTarget target,
  required String userId,
  required String name,
}) async {
  final block = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: AppConstants.sheetRadius),
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DangerTile(
            icon: Icons.flag_outlined,
            label: 'moderation.report_${target.type}'.tr(),
            onTap: () => Navigator.of(context).pop(false),
          ),
          DangerTile(
            icon: Icons.block,
            label: 'moderation.block_person'.tr(),
            onTap: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    ),
  );
  if (block == null || !context.mounted) return false;
  if (block) return blockPerson(context, userId: userId, name: name);
  await showReportSheet(context, target);
  return false;
}

/// A red row of a light sheet or card.
class DangerTile extends StatelessWidget {
  const DangerTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon, color: AppColors.error),
    title: Text(
      label,
      style: AppTypography.body1.copyWith(color: AppColors.error),
    ),
    onTap: onTap,
  );
}

/// Pops `null` for Cancel, else whether the user also wants to report.
class _BlockDialog extends StatelessWidget {
  const _BlockDialog({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    Widget action(String key, {bool? answer, Color color = AppColors.error}) =>
        TextButton(
          onPressed: () => Navigator.of(context).pop(answer),
          child: Text(key.tr(), style: TextStyle(color: color)),
        );

    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: Text(
        'moderation.block_title'.tr(namedArgs: {'name': name}),
        style: AppTypography.subtitle1,
      ),
      content: Text('moderation.block_body'.tr(), style: AppTypography.body2),
      actions: [
        action('moderation.cancel', color: AppColors.textSecondary),
        action('moderation.block_and_report', answer: true),
        action('moderation.block', answer: false),
      ],
    );
  }
}

void _show(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
