import 'package:flutter/material.dart';

import 'fuel_style.dart';

/// A label at the start and its value at the end, as in the prototype's
/// fueling summary and receipt cards (`refueling_summary_card.dart`,
/// `receipt_details_card.dart`). [highlight] makes the value bold green (the
/// amount charged).
class InfoRow extends StatelessWidget {
  const InfoRow({
    super.key,
    required this.label,
    required this.value,
    this.valueWidget,
    this.highlight = false,
  });

  final String label;
  final String value;
  final Widget? valueWidget;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final valueStyle = TextStyle(
      fontFamily: FuelFont.family,
      fontSize: highlight ? 17 : 14.5,
      fontWeight: highlight ? FontWeight.w800 : FontWeight.w700,
      color: highlight ? FuelColors.primary : FuelColors.textPrimary,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: FuelFont.family,
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: FuelColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: DefaultTextStyle.merge(
                style: valueStyle,
                textAlign: TextAlign.end,
                child: valueWidget ?? Text(value, textAlign: TextAlign.end),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
