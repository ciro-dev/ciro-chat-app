import 'package:flutter/material.dart';

import 'fuel_style.dart';

/// The prototype's light header (design/screens.md §9): Back at the start
/// side, only when [onBack] is set (PU-007); the title and its step label in
/// the middle; Close at the end side.
class FlowHeader extends StatelessWidget {
  const FlowHeader({
    super.key,
    required this.title,
    this.stepLabel,
    this.onClose,
    this.onBack,
  });

  final String title;
  final String? stepLabel;
  final VoidCallback? onClose;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final strings = MaterialLocalizations.of(context);
    // Grows with large text instead of overflowing.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 72),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
        child: Row(
          children: [
            HeaderButton(
              key: onBack == null ? null : const ValueKey('header-back'),
              icon: Icons.arrow_back_ios_rounded,
              onTap: onBack,
              tooltip: strings.backButtonTooltip,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: FuelText.pageTitle,
                  ),
                  if (stepLabel != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      stepLabel!,
                      textAlign: TextAlign.center,
                      style: FuelText.stepSubtitle,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            HeaderButton(
              key: onClose == null ? null : const ValueKey('header-close'),
              icon: Icons.close_rounded,
              onTap: onClose,
              tooltip: strings.closeButtonTooltip,
            ),
          ],
        ),
      ),
    );
  }
}

/// The prototype's white header button: rounded square, light shadow, no
/// border. An empty slot of the same size when [onTap] is `null`, so the
/// title stays centered.
class HeaderButton extends StatelessWidget {
  const HeaderButton({
    super.key,
    required this.icon,
    this.onTap,
    this.tooltip,
    this.size = FuelSizes.headerButton,
    this.radius = FuelRadius.headerButton,
    this.shadow = FuelColors.headerButtonShadow,
    this.borderColor,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final double size;
  final double radius;
  final List<BoxShadow> shadow;

  /// A hairline border; Fuel home's Back has one.
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    if (onTap == null) return SizedBox(width: size, height: size);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: borderColor == null
          ? BorderSide.none
          : BorderSide(color: borderColor!, width: 0.4),
    );
    return Tooltip(
      message: tooltip ?? '',
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: shadow,
        ),
        child: Material(
          color: FuelColors.surface,
          shape: shape,
          child: InkWell(
            customBorder: shape,
            onTap: onTap,
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(icon, size: 19, color: FuelColors.textPrimary),
            ),
          ),
        ),
      ),
    );
  }
}
