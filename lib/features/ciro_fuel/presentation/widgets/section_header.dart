import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'fuel_style.dart';

/// A section title (the prototype's 18 w700) with an optional link at the
/// other end ("See all", "Add car"). A Wrap, so at a large text size the
/// link drops below.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.actionKey,
    this.actionIcon,
    this.actionSvg,
    this.onAction,
  });

  final String title;
  final String? actionLabel;
  final Key? actionKey;
  final IconData? actionIcon;

  /// A prototype icon (design §9.3) for the link; wins over [actionIcon].
  final String? actionSvg;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final label = actionLabel;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Text(title, style: FuelText.sectionTitle),
        if (label != null && onAction != null)
          actionIcon == null && actionSvg == null
              ? TextButton(
                  key: actionKey,
                  onPressed: onAction,
                  child: Text(label),
                )
              : TextButton.icon(
                  key: actionKey,
                  onPressed: onAction,
                  icon: actionSvg != null
                      ? SvgPicture.asset(
                          actionSvg!,
                          width: 20,
                          height: 20,
                          colorFilter: const ColorFilter.mode(
                            FuelColors.primary,
                            BlendMode.srcIn,
                          ),
                        )
                      : Icon(actionIcon, size: 20),
                  label: Text(label),
                ),
      ],
    );
  }
}
