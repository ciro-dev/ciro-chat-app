import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/activity_item.dart';
import 'decline_reason_text.dart';
import 'money_text.dart';

/// One row of the activity list (FR-043, FR-070, FR-080): what happened, when,
/// the amount signed by direction (from the child's point of view), the
/// decline reason for a refused purchase, and the parent's note.
class ActivityTile extends StatelessWidget {
  final ActivityItem item;

  const ActivityTile({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final locale = context.locale.toString();
    final color = _color(item);
    final title = _title(item);
    final when = DateFormat.MMMd(
      locale,
    ).add_jm().format(item.occurredAt.toLocal());
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(_icon(item.kind), size: 20, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  when,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                if (item.declineReason != null)
                  DeclineReasonText(
                    item.declineReason!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.error,
                    ),
                  ),
                if (item.note != null && item.note!.isNotEmpty)
                  Text(
                    '“${item.note}”',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Never cut an amount off with "…": cap its width and shrink it to fit.
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 130),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: MoneyText(
                item.amount,
                signed: false,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: _amountColor(item),
                ),
                prefix: _prefix(item.direction),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// A purchase shows the merchant; everything else shows what it is.
  static String _title(ActivityItem item) {
    final merchant = item.merchantName;
    final kind = item.kind;
    final label = kind == null
        ? 'allowance.activityKinds.unknown'.tr()
        : 'allowance.activityKinds.${kind.wireName}'.tr();
    final isCard =
        kind == ActivityKind.purchase ||
        kind == ActivityKind.purchaseDeclined ||
        kind == ActivityKind.refund ||
        kind == ActivityKind.purchaseReversal;
    if (isCard && merchant != null && merchant.isNotEmpty) {
      return kind == ActivityKind.purchase ? merchant : '$label · $merchant';
    }
    return label;
  }

  static String _prefix(MoneyDirection d) => switch (d) {
    MoneyDirection.incoming => '+',
    MoneyDirection.outgoing => '−',
    MoneyDirection.none => '',
  };

  static Color _amountColor(ActivityItem item) => switch (item.direction) {
    MoneyDirection.incoming => AppColors.success,
    MoneyDirection.outgoing => AppColors.textPrimary,
    MoneyDirection.none => AppColors.textSecondary,
  };

  static Color _color(ActivityItem item) => switch (item.kind) {
    ActivityKind.purchaseDeclined ||
    ActivityKind.payoutFailed ||
    ActivityKind.requestDeclined => AppColors.error,
    ActivityKind.requestExpired ||
    ActivityKind.requestCancelled => AppColors.textSecondary,
    _ => switch (item.direction) {
      MoneyDirection.incoming => AppColors.success,
      MoneyDirection.outgoing => AppColors.primary,
      MoneyDirection.none => AppColors.textSecondary,
    },
  };

  static IconData _icon(ActivityKind? kind) => switch (kind) {
    ActivityKind.purchase => Icons.shopping_bag_outlined,
    ActivityKind.purchaseDeclined => Icons.block,
    ActivityKind.refund => Icons.undo,
    ActivityKind.purchaseReversal => Icons.undo,
    ActivityKind.allowancePayout => Icons.savings_outlined,
    ActivityKind.payoutFailed => Icons.error_outline,
    ActivityKind.topUp => Icons.add_circle_outline,
    ActivityKind.pullBack => Icons.remove_circle_outline,
    ActivityKind.requestApproved => Icons.check_circle_outline,
    ActivityKind.requestDeclined => Icons.cancel_outlined,
    ActivityKind.requestExpired => Icons.timer_off_outlined,
    ActivityKind.requestCancelled => Icons.remove_circle_outline,
    ActivityKind.unlinkReturn => Icons.keyboard_return,
    null => Icons.receipt_long_outlined,
  };
}
