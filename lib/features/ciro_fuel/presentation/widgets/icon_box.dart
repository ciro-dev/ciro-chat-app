import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'fuel_style.dart';

/// The rounded light-green square that holds an icon in the prototype's rows:
/// a Material [icon], or a prototype SVG with [IconBox.svg] (design §9.3).
class IconBox extends StatelessWidget {
  const IconBox(
    IconData this.icon, {
    super.key,
    this.size = 52,
    this.color = FuelColors.primary,
    this.background = FuelColors.primaryLight,
    this.radius = FuelRadius.iconBox,
  }) : asset = null;

  /// A prototype SVG (a `FuelAssets` path), tinted [color].
  const IconBox.svg(
    String this.asset, {
    super.key,
    this.size = FuelSizes.rowIcon,
    this.color = FuelColors.primary,
    this.background = FuelColors.primaryLight,
    this.radius = FuelRadius.rowIcon,
  }) : icon = null;

  final IconData? icon;
  final String? asset;
  final double size;
  final Color color;
  final Color background;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final glyph = size * 0.5;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: asset != null
          ? SvgPicture.asset(
              asset!,
              width: glyph,
              height: glyph,
              colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
            )
          : Icon(icon, size: size * 0.46, color: color),
    );
  }
}
