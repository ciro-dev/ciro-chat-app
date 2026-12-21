import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_constants.dart';
import '../../domain/entities/child_summary.dart';
import '../../domain/entities/money.dart';
import 'money_text.dart';

/// "Available today" shown largest, then what is left of this month's
/// allowance and the balance (FR-070, US4-1, SC-010). The reset time comes
/// from the server's `nextDay.startsAt` (00:00 Asia/Riyadh) and is shown in
/// the device's own time zone, which matters for a child abroad.
class AllowanceFiguresCard extends StatelessWidget {
  final ChildSummary summary;

  const AllowanceFiguresCard({super.key, required this.summary});

  @override
  Widget build(BuildContext context) {
    final locale = context.locale.toString();
    final reset = summary.nextDay?.startsAt;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, AppColors.walletGradientEnd],
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'allowance.figures.availableToday'.tr(),
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: MoneyText(
              summary.availableToday,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 40,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          if (reset != null) ...[
            const SizedBox(height: 2),
            Text(
              'allowance.figures.resetsAt'.tr(
                namedArgs: {
                  'time': DateFormat.jm(locale).format(reset.toLocal()),
                },
              ),
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
          const SizedBox(height: AppConstants.spacingMd),
          Row(
            children: [
              Expanded(
                child: _Secondary(
                  label: 'allowance.figures.leftThisMonth'.tr(),
                  value: summary.leftThisMonth,
                ),
              ),
              Expanded(
                child: _Secondary(
                  label: 'allowance.figures.balance'.tr(),
                  value: summary.balance,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Secondary extends StatelessWidget {
  final String label;
  final Money value;

  const _Secondary({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 12),
        ),
        const SizedBox(height: 2),
        MoneyText(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
