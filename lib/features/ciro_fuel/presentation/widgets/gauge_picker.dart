import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/readings.dart';
import '../../domain/rules/liters_display.dart';
import '../../domain/rules/tank_level.dart';
import 'check_row.dart';
import 'fuel_assets.dart';
import 'fuel_style.dart';
import 'icon_box.dart';

String gaugeLabel(GaugePosition p) => switch (p) {
  GaugePosition.empty => 'fuel.capture.gauge_empty'.tr(),
  GaugePosition.quarter => 'fuel.capture.gauge_quarter'.tr(),
  GaugePosition.half => 'fuel.capture.gauge_half'.tr(),
  GaugePosition.threeQuarters => 'fuel.capture.gauge_three_quarters'.tr(),
  GaugePosition.full => 'fuel.capture.gauge_full'.tr(),
};

/// A level the camera read, in eighths (FR-048): the quarter marks keep the
/// picker's words; the odd eighths are shown as fractions in both languages.
String gaugeLevelLabel(GaugeLevel level) => switch (level.eighths) {
  0 => gaugeLabel(GaugePosition.empty),
  1 => '⅛',
  2 => gaugeLabel(GaugePosition.quarter),
  3 => '⅜',
  4 => gaugeLabel(GaugePosition.half),
  5 => '⅝',
  6 => gaugeLabel(GaugePosition.threeQuarters),
  7 => '⅞',
  _ => gaugeLabel(GaugePosition.full),
};

/// The eighth that [levelMl] is for a [capacityMl] tank, if it is one: a
/// picked position is always one (¼ is 2/8).
GaugeLevel? gaugeLevelOf(int levelMl, int capacityMl) {
  for (var e = 0; e <= 8; e++) {
    final g = GaugeLevel(e);
    if (g.levelMl(capacityMl) == levelMl) return g;
  }
  return null;
}

/// The fuel gauge row when the camera read it (FR-048, PU-031): the level
/// and the liters it means, read-only. Only Rescan changes it (FR-024).
class GaugeReadRow extends StatelessWidget {
  const GaugeReadRow({
    super.key,
    required this.level,
    required this.capacityMl,
  });

  final GaugeLevel level;
  final int? capacityMl;

  @override
  Widget build(BuildContext context) {
    final cap = capacityMl;
    final value = [
      gaugeLevelLabel(level),
      if (cap != null)
        '${LitersDisplay.format(level.levelMl(cap), decimals: 3)} '
            '${'fuel.common.liters'.tr()}',
    ].join(' · ');
    return Padding(
      key: const ValueKey('gauge-read'),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          const IconBox.svg(FuelAssets.indicator),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('fuel.capture.row_gauge'.tr(), style: FuelText.rowLabel),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: FuelText.rowValue.copyWith(color: FuelColors.primary),
                ),
                const SizedBox(height: 2),
                Text(
                  'fuel.capture.gauge_read_note'.tr(),
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: FuelColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const StatusCircle(),
        ],
      ),
    );
  }
}

/// Empty, ¼, ½, ¾ or full, **none preselected** (FR-045), each with the liters
/// it means for this tank: the fuel gauge row of the review card (PU-031,
/// R-6), with the prototype's pill chips. On step 1 it shows only when the
/// camera didn't read the gauge ([GaugeReadRow] otherwise, FR-048). On
/// dashboard-after it shows only when the step-1 level is missing, and then
/// asks where the gauge was before fueling ([beforeFueling]).
class GaugePicker extends StatelessWidget {
  const GaugePicker({
    super.key,
    required this.capacityMl,
    required this.selected,
    required this.onPick,
    this.beforeFueling = false,
  });

  final int? capacityMl;
  final GaugePosition? selected;
  final ValueChanged<GaugePosition> onPick;
  final bool beforeFueling;

  @override
  Widget build(BuildContext context) {
    final cap = capacityMl;
    final picked = selected;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const IconBox.svg(FuelAssets.indicator),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (beforeFueling
                              ? 'fuel.capture.gauge_before'
                              : 'fuel.capture.row_gauge')
                          .tr(),
                      style: FuelText.rowLabel,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      picked != null
                          ? gaugeLabel(picked)
                          : (beforeFueling
                                    ? 'fuel.capture.gauge_title_before'
                                    : 'fuel.capture.gauge_title')
                                .tr(),
                      style: FuelText.rowValue.copyWith(
                        color: picked != null
                            ? FuelColors.primary
                            : FuelColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              if (picked != null) ...[
                const SizedBox(width: 12),
                const StatusCircle(),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in GaugePosition.values)
                ChoiceChip(
                  key: ValueKey('gauge-${p.name}'),
                  selected: selected == p,
                  onSelected: (_) => onPick(p),
                  showCheckmark: false,
                  backgroundColor: FuelColors.surface,
                  selectedColor: FuelColors.primary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(FuelRadius.pill),
                    side: BorderSide(
                      color: selected == p
                          ? FuelColors.primary
                          : FuelColors.border,
                    ),
                  ),
                  label: Text.rich(
                    TextSpan(
                      text: gaugeLabel(p),
                      style: TextStyle(
                        fontFamily: FuelFont.family,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: selected == p
                            ? Colors.white
                            : FuelColors.textPrimary,
                      ),
                      children: [
                        if (cap != null)
                          TextSpan(
                            text:
                                '  ${LitersDisplay.format(tankLevelMl(p, cap), decimals: 3)} ${'fuel.common.liters'.tr()}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: selected == p
                                  ? Colors.white.withValues(alpha: 0.85)
                                  : FuelColors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          if (picked == null) ...[
            const SizedBox(height: 8),
            Text(
              'fuel.capture.gauge_hint'.tr(),
              style: const TextStyle(
                fontSize: 12.5,
                color: FuelColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
