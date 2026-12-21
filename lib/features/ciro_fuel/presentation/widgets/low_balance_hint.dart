import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../family_allowance/domain/entities/money.dart';
import '../../../family_allowance/presentation/widgets/money_text.dart';
import 'fuel_assets.dart';
import 'fuel_style.dart';

/// "Your wallet may not cover a full tank" (FR-016, informational only).
/// A driver gets no balance (it is the owner's); the owner's own car shows it.
class LowBalanceHintBanner extends StatelessWidget {
  const LowBalanceHintBanner({super.key, this.balanceHalalas, this.onTopUp});

  final int? balanceHalalas;

  /// Shown on the owner's own car only: a way to add money.
  final VoidCallback? onTopUp;

  @override
  Widget build(BuildContext context) {
    final balance = balanceHalalas;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: FuelColors.warningLight,
        borderRadius: BorderRadius.circular(FuelRadius.iconBox),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SvgPicture.asset(
            FuelAssets.info,
            width: 22,
            height: 22,
            colorFilter: const ColorFilter.mode(
              FuelColors.warning,
              BlendMode.srcIn,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'fuel.start.low_balance_title'.tr(),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                if (balance == null)
                  Text('fuel.start.low_balance_driver'.tr())
                else ...[
                  _BalanceLine(balance),
                  if (onTopUp != null)
                    TextButton(
                      key: const ValueKey('low-balance-top-up'),
                      onPressed: onTopUp,
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 32),
                        alignment: AlignmentDirectional.centerStart,
                      ),
                      child: Text('fuel.home.top_up'.tr()),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BalanceLine extends StatelessWidget {
  const _BalanceLine(this.halalas);

  final int halalas;

  @override
  Widget build(BuildContext context) {
    final text = 'fuel.start.low_balance_balance'.tr(
      namedArgs: {
        'balance': formatMoney(
          Money(halalas),
          context.locale.toString(),
          currency: 'fuel.common.sar'.tr(),
        ),
      },
    );
    return Text(text, style: const TextStyle(color: FuelColors.textPrimary));
  }
}
