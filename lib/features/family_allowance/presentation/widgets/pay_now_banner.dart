import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/child_summary.dart';
import 'money_text.dart';

/// Shown from `summary.failedPayout` (FR-032): the monthly allowance couldn't
/// be paid. The text depends on why: a short wallet, or a problem on Ciro's
/// side (which never mentions funds).
class PayNowBanner extends StatelessWidget {
  final FailedPayout payout;
  final String childName;
  final bool busy;
  final VoidCallback onPay;

  const PayNowBanner({
    super.key,
    required this.payout,
    required this.childName,
    required this.onPay,
    this.busy = false,
  });

  /// The last day the payout can still be paid: the day before the next payout date.
  static DateTime? lastPayableDay(String? payableUntil) {
    final until = payableUntil == null ? null : DateTime.tryParse(payableUntil);
    return until?.subtract(const Duration(minutes: 1)).toLocal();
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.locale.toString();
    final key = payout.failureReason == PayoutFailureReason.serviceUnavailable
        ? 'allowance.payNow.serviceUnavailable'
        : 'allowance.payNow.insufficientFunds';
    final amount = formatMoney(
      payout.amount,
      locale,
      currency: 'allowance.currency'.tr(),
    );
    final deadline = lastPayableDay(payout.payableUntil);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.warning_amber_rounded, color: AppColors.warning),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  key.tr(namedArgs: {'name': childName, 'amount': amount}),
                  style: const TextStyle(fontSize: 14),
                ),
              ),
            ],
          ),
          if (deadline != null) ...[
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 34),
              child: Text(
                'allowance.payNow.until'.tr(
                  namedArgs: {
                    'date': DateFormat.yMMMd(locale).format(deadline),
                  },
                ),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton(
              onPressed: busy ? null : onPay,
              child: busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text('allowance.payNow.button'.tr()),
            ),
          ),
        ],
      ),
    );
  }
}
