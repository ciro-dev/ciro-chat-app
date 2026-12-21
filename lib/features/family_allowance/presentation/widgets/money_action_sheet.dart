import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/money.dart';
import 'amount_input.dart';
import 'money_text.dart';

enum MoneyAction { topUp, pullBack }

/// Bottom sheet that asks for an amount for a top-up or a pull-back. It
/// returns the amount, or null when dismissed; the caller confirms with the
/// device unlock and sends the request. For a pull-back, [max] is the child's
/// balance and a larger amount is refused in the sheet (US6-3).
Future<Money?> showMoneyActionSheet(
  BuildContext context, {
  required MoneyAction action,
  required String childName,
  Money? max,
}) {
  return showModalBottomSheet<Money>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) => Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        20,
        16,
        16 + MediaQuery.of(sheetContext).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: MoneyActionSheet(
          action: action,
          childName: childName,
          max: max,
          onSubmitted: (amount) => Navigator.of(sheetContext).pop(amount),
        ),
      ),
    ),
  );
}

class MoneyActionSheet extends StatelessWidget {
  final MoneyAction action;
  final String childName;
  final Money? max;
  final ValueChanged<Money> onSubmitted;

  const MoneyActionSheet({
    super.key,
    required this.action,
    required this.childName,
    required this.onSubmitted,
    this.max,
  });

  @override
  Widget build(BuildContext context) {
    final isTopUp = action == MoneyAction.topUp;
    final locale = context.locale.toString();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          (isTopUp
                  ? 'allowance.money.topUpTitle'
                  : 'allowance.money.pullBackTitle')
              .tr(namedArgs: {'name': childName}),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        if (!isTopUp && max != null) ...[
          const SizedBox(height: 4),
          Text(
            'allowance.money.pullBackMax'.tr(
              namedArgs: {
                'max': formatMoney(
                  max!,
                  locale,
                  currency: 'allowance.currency'.tr(),
                ),
              },
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textSecondary),
          ),
        ],
        const SizedBox(height: 12),
        AmountNumpadInput(
          onSubmitted: onSubmitted,
          max: isTopUp ? null : max,
          maxErrorKey: 'allowance.errors.AMOUNT_EXCEEDS_CHILD_BALANCE',
        ),
      ],
    );
  }
}
