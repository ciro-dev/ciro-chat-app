import 'package:flutter/material.dart';

import 'fuel_assets.dart';
import 'fuel_style.dart';

/// The prototype's "ciro FUEL" logo image (design/screens.md §9.3). The words
/// are Latin and drawn in the image, so the logo reads the same in Arabic.
class FuelLogo extends StatelessWidget {
  const FuelLogo({super.key, this.height = 30, this.onDark = false});

  final double height;

  /// The image's "ciro" is dark, so on a dark card it sits on a white plate.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      FuelAssets.logo,
      height: height,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => SizedBox(height: height),
    );
    return Semantics(
      label: 'Ciro Fuel',
      excludeSemantics: true,
      child: onDark
          ? Container(
              padding: EdgeInsets.symmetric(
                horizontal: height * 0.3,
                vertical: height * 0.15,
              ),
              decoration: BoxDecoration(
                color: FuelColors.surface,
                borderRadius: BorderRadius.circular(FuelRadius.pill),
              ),
              child: image,
            )
          : image,
    );
  }
}
