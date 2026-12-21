import 'package:flutter/material.dart';

import 'fuel_style.dart';
import 'icon_box.dart';

/// How a value in a review looks: read and fine, read with a warning
/// (FR-042, FR-046), or plain information.
enum CheckStatus { ok, warning, none }

/// One line of a review card, as the prototype's `captured_details_card.dart`
/// (design/screens.md §9): a 40 px icon box, the label, the value under it
/// and a status mark at the other end.
class CheckRow extends StatelessWidget {
  const CheckRow({
    super.key,
    this.icon,
    this.svg,
    required this.title,
    required this.value,
    this.status = CheckStatus.ok,
  }) : assert(icon != null || svg != null, 'an icon or an SVG');

  final IconData? icon;

  /// A prototype SVG (a `FuelAssets` path); wins over [icon].
  final String? svg;
  final String title;

  /// Text or a [MoneyText]; it takes the row's value color.
  final Widget value;
  final CheckStatus status;

  @override
  Widget build(BuildContext context) {
    final warn = status == CheckStatus.warning;
    final color = warn ? FuelColors.warning : FuelColors.primary;
    final background = warn ? FuelColors.warningLight : FuelColors.primaryLight;
    final valueColor = switch (status) {
      CheckStatus.ok => FuelColors.primary,
      CheckStatus.warning => FuelColors.warning,
      CheckStatus.none => FuelColors.textPrimary,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          svg != null
              ? IconBox.svg(svg!, color: color, background: background)
              : IconBox(
                  icon!,
                  size: FuelSizes.rowIcon,
                  radius: FuelRadius.rowIcon,
                  color: color,
                  background: background,
                ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: FuelText.rowLabel),
                const SizedBox(height: 2),
                DefaultTextStyle.merge(
                  style: FuelText.rowValue.copyWith(color: valueColor),
                  child: value,
                ),
              ],
            ),
          ),
          if (status != CheckStatus.none) ...[
            const SizedBox(width: 12),
            StatusCircle(warning: warn),
          ],
        ],
      ),
    );
  }
}

/// The filled circle at the end of a check row, or of a review header.
class StatusCircle extends StatelessWidget {
  const StatusCircle({super.key, this.warning = false, this.size = 24});

  final bool warning;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: warning ? FuelColors.warning : FuelColors.primary,
        shape: BoxShape.circle,
      ),
      child: Icon(
        warning ? Icons.priority_high_rounded : Icons.check_rounded,
        size: size * 0.6,
        color: Colors.white,
      ),
    );
  }
}

/// A white card holding rows with lines between them.
class RowsCard extends StatelessWidget {
  const RowsCard({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
  });

  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: fuelCardDecoration(shadow: true),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(),
            children[i],
          ],
        ],
      ),
    );
  }
}
