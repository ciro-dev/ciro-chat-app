import 'package:flutter/widgets.dart';
import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/features/moderation/presentation/widgets/report_sheet.dart';
import 'package:ciro_chat_app/features/reels/domain/repositories/reels_repository.dart';

/// v4 (FR-068/FR-069): reports a reel. Opened from the 3-dots more-options
/// sheet's Report entry.
Future<void> showReportReasonsSheet(BuildContext context, String reelId) =>
    showReportReasons(
      context,
      titleKey: 'reels.report_title',
      alreadyKey: 'reels.report_already',
      send: (reason, {customReason}) => getIt<ReelsRepository>().reportReel(
        reelId,
        reason,
        customReason: customReason,
      ),
    );
