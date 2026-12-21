import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../family_allowance/domain/entities/money.dart';
import '../../../../family_allowance/presentation/widgets/money_text.dart';
import '../../../domain/entities/fuel_enums.dart';
import '../../../domain/entities/fuel_estimate.dart';
import '../../bloc/fuel_to_ask_cubit.dart';
import '../../widgets/fuel_assets.dart';
import '../../widgets/fuel_error_text.dart';
import '../../widgets/fuel_labels.dart';
import '../../widgets/fuel_style.dart';

/// Step 2, fueling (FR-037, PU-040, PU-041): which fuel to ask for, the
/// published price and when it was updated, the approximate quantity and
/// amount when the tank and the level are known, and the reminder that
/// payment is automatic. Continue opens the pump camera.
class FuelToAskView extends StatelessWidget {
  const FuelToAskView({
    super.key,
    required this.fuelType,
    required this.onContinue,
    this.capacityMl,
    this.levelBeforeMl,
  });

  final FuelType? fuelType;
  final VoidCallback onContinue;

  /// For the estimate, sent again on Retry.
  final int? capacityMl;
  final int? levelBeforeMl;

  @override
  Widget build(BuildContext context) {
    final fuel = fuelType;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: FuelSizes.page,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 22),
                const Center(child: _FuelBadge()),
                const SizedBox(height: 28),
                Text(
                  'fuel.session.fuel_to_ask_title'.tr(
                    namedArgs: {
                      'fuel': fuel == null ? '' : fuelTypeLabel(fuel),
                    },
                  ),
                  key: const ValueKey('ask-title'),
                  textAlign: TextAlign.center,
                  style: FuelText.askTitle,
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    'fuel.session.fuel_to_ask_body'.tr(),
                    textAlign: TextAlign.center,
                    style: FuelText.body,
                  ),
                ),
                const SizedBox(height: 32),
                BlocBuilder<FuelToAskCubit, FuelToAskState>(
                  builder: (context, state) => switch (state) {
                    FuelToAskLoading() => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    FuelToAskError(:final code) => Container(
                      padding: const EdgeInsets.all(16),
                      decoration: fuelCardDecoration(),
                      child: Column(
                        children: [
                          FuelErrorText(code, textAlign: TextAlign.center),
                          TextButton(
                            key: const ValueKey('retry-price'),
                            onPressed: () =>
                                context.read<FuelToAskCubit>().load(
                                  fuel,
                                  capacityMl: capacityMl,
                                  levelBeforeMl: levelBeforeMl,
                                ),
                            child: Text('fuel.common.retry'.tr()),
                          ),
                        ],
                      ),
                    ),
                    FuelToAskReady(
                      :final priceMilli,
                      :final updatedAt,
                      :final estimate,
                    ) =>
                      _SummaryCard(
                        milli: priceMilli,
                        updatedAt: updatedAt,
                        estimate: estimate,
                      ),
                  },
                ),
                const SizedBox(height: 14),
                const _AutoPayBanner(),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
        Padding(
          padding: FuelSizes.bottomBar,
          child: SizedBox(
            height: FuelSizes.button,
            child: FilledButton(
              key: const ValueKey('continue'),
              onPressed: onContinue,
              style: FilledButton.styleFrom(
                backgroundColor: FuelColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(FuelRadius.button),
                ),
                textStyle: FuelText.button,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      'fuel.session.fuel_to_ask_continue'.tr(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.camera_alt_outlined, size: 21),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The prototype's badge: the green fuel pump in two soft rings.
class _FuelBadge extends StatelessWidget {
  const _FuelBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 156,
      height: 156,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: FuelColors.primary.withValues(alpha: 0.06),
      ),
      child: Container(
        width: 118,
        height: 118,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: FuelColors.primary.withValues(alpha: 0.10),
        ),
        child: Container(
          width: 84,
          height: 84,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: FuelColors.surface,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: FuelColors.primary.withValues(alpha: 0.12),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: SvgPicture.asset(FuelAssets.greenFuel, width: 34, height: 34),
        ),
      ),
    );
  }
}

/// The expected quantity, the price per liter and when it was updated, and
/// the approximate amount (PU-041). The two estimates say "about" and show
/// only with an [estimate].
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.milli,
    required this.updatedAt,
    required this.estimate,
  });

  final int milli;
  final DateTime updatedAt;
  final FuelEstimate? estimate;

  @override
  Widget build(BuildContext context) {
    final locale = context.locale.toString();
    final when = DateFormat.yMMMd(locale).add_jm().format(updatedAt.toLocal());
    final e = estimate;
    final rows = <(String, Widget)>[
      if (e != null)
        (
          'fuel.session.expected_quantity'.tr(),
          Text(
            'fuel.session.about_liters'.tr(
              namedArgs: {
                'liters': NumberFormat.decimalPattern(
                  locale,
                ).format((e.expectedMl / 1000).round()),
              },
            ),
          ),
        ),
      (
        'fuel.session.fuel_to_ask_price'.tr(),
        milli % 10 == 0
            ? MoneyText(Money(milli ~/ 10), textAlign: TextAlign.end)
            : Text(
                '${(milli / 1000).toStringAsFixed(3)} ${'fuel.common.sar'.tr()}',
              ),
      ),
      ('fuel.session.price_updated'.tr(), Text(when)),
      if (e != null)
        (
          'fuel.session.approx_amount'.tr(),
          Text(
            'fuel.session.about_amount'.tr(
              namedArgs: {
                'amount': NumberFormat(
                  '#,##0.00',
                  locale,
                ).format(e.amountHalalas / 100),
              },
            ),
          ),
        ),
    ];
    return Container(
      key: const ValueKey('summary-card'),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: FuelColors.surface,
        borderRadius: BorderRadius.circular(FuelRadius.card),
        boxShadow: FuelColors.cardShadow,
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              const Divider(
                height: 22,
                thickness: 1,
                color: FuelColors.divider,
              ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    rows[i].$1,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: FuelColors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: DefaultTextStyle.merge(
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: FuelColors.textPrimary,
                    ),
                    child: rows[i].$2,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// "Payment is made automatically after you photograph the pump."
class _AutoPayBanner extends StatelessWidget {
  const _AutoPayBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: FuelColors.primaryLight,
        borderRadius: BorderRadius.circular(FuelRadius.iconBox),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SvgPicture.asset(FuelAssets.shield, width: 19, height: 19),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              'fuel.session.pay_tip'.tr(),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: FuelColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
