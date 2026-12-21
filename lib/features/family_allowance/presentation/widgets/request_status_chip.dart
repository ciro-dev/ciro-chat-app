import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/allowance_request.dart';
import 'money_text.dart';

/// Color for each of the six statuses.
Color requestStatusColor(RequestStatus status) => switch (status) {
  RequestStatus.pending => AppColors.warning,
  RequestStatus.approved => AppColors.success,
  RequestStatus.partiallyApproved => AppColors.info,
  RequestStatus.declined => AppColors.error,
  RequestStatus.expired => AppColors.textSecondary,
  RequestStatus.cancelled => AppColors.textSecondary,
};

/// A request's state at a glance: the status, the approved amount when the
/// parent paid something, and the parent's note (FR-054, FR-057). Covers all
/// six statuses: pending, approved, partially approved, declined, expired,
/// cancelled.
class RequestStatusChip extends StatelessWidget {
  final AllowanceRequest request;

  /// Show the requested amount ("50.00 SAR · Waiting for answer").
  final bool showRequestedAmount;

  const RequestStatusChip({
    super.key,
    required this.request,
    this.showRequestedAmount = true,
  });

  @override
  Widget build(BuildContext context) {
    final color = requestStatusColor(request.status);
    final paid = request.approvedAmount;
    final showsPaid =
        paid != null &&
        (request.status == RequestStatus.approved ||
            request.status == RequestStatus.partiallyApproved);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            children: [
              Icon(_icon(request.status), size: 16, color: color),
              Text(
                'allowance.requestStatus.${request.status.wireName}'.tr(),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: color,
                  fontSize: 13,
                ),
              ),
              if (showsPaid)
                MoneyText(
                  paid,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: color,
                    fontSize: 13,
                  ),
                )
              else if (showRequestedAmount)
                MoneyText(
                  request.amount,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
            ],
          ),
          if (request.parentNote != null && request.parentNote!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '“${request.parentNote}”',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  IconData _icon(RequestStatus status) => switch (status) {
    RequestStatus.pending => Icons.hourglass_top,
    RequestStatus.approved => Icons.check_circle,
    RequestStatus.partiallyApproved => Icons.check_circle_outline,
    RequestStatus.declined => Icons.cancel,
    RequestStatus.expired => Icons.timer_off,
    RequestStatus.cancelled => Icons.remove_circle_outline,
  };
}
