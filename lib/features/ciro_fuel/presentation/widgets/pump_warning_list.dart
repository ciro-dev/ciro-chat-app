import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../domain/entities/fuel_enums.dart';
import 'fuel_style.dart';

String pumpWarningText(PumpWarning w) => switch (w) {
  PumpWarning.stationFuelUnsupported => 'fuel.capture.warn_station_fuel'.tr(),
  PumpWarning.litersOverTank => 'fuel.capture.warn_liters_over_tank'.tr(),
  PumpWarning.priceMismatch => 'fuel.capture.warn_price_mismatch'.tr(),
  PumpWarning.totalMismatch => 'fuel.capture.warn_total_mismatch'.tr(),
  PumpWarning.odometerDrop => 'fuel.capture.warn_odometer_drop'.tr(),
  PumpWarning.odometerBelowRegistered =>
    'fuel.capture.warn_odometer_below_registered'.tr(),
};

/// Each warning says the payment will probably be rejected and suggests
/// Rescan. None of them blocks Continue (FR-042, FR-046).
class PumpWarningList extends StatelessWidget {
  const PumpWarningList({super.key, required this.warnings});

  final Set<PumpWarning> warnings;

  @override
  Widget build(BuildContext context) {
    if (warnings.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        for (final w in PumpWarning.values.where(warnings.contains))
          Container(
            key: ValueKey('warning-${w.name}'),
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: FuelColors.warningLight,
              borderRadius: BorderRadius.circular(FuelRadius.iconBox),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: FuelColors.warning,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${pumpWarningText(w)} ${'fuel.capture.warn_suffix'.tr()}',
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: FuelColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
