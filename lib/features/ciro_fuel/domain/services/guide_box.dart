import 'dart:ui' show Rect, Size;

import 'package:equatable/equatable.dart';

/// The rectangle the driver aims the phone at, as fractions (0–1) of the
/// camera preview (R7). Only text inside it is read (FR-020).
class GuideBox extends Equatable {
  const GuideBox({
    required this.widthFraction,
    required this.heightFraction,
    this.centerX = 0.5,
    this.centerY = 0.5,
  });

  /// Wide and short: a dashboard odometer and D.T.E. line.
  static const GuideBox dashboard = GuideBox(
    widthFraction: 0.86,
    heightFraction: 0.34,
  );

  /// Step 1 when the fuel gauge is read (R48): taller, so the odometer and
  /// the gauge fit together.
  static const GuideBox dashboardWithGauge = GuideBox(
    widthFraction: 0.86,
    heightFraction: 0.46,
  );

  /// The dashboard steps held sideways (R53): the whole cluster, on the
  /// landscape layout, left of the controls' column.
  static const GuideBox dashboardSideways = GuideBox(
    widthFraction: 0.66,
    heightFraction: 0.5,
    centerX: 0.45,
    centerY: 0.5,
  );

  /// The clockwise turn that makes a portrait picture upright when the phone
  /// is held on its side with its top to the left (R53).
  static const int sidewaysTurnDegrees = 270;

  /// Taller, because pump displays stack three rows.
  static const GuideBox pump = GuideBox(
    widthFraction: 0.80,
    heightFraction: 0.46,
  );

  final double widthFraction;
  final double heightFraction;
  final double centerX;
  final double centerY;

  /// The box in preview logical pixels.
  Rect toRect(Size preview) {
    final w = preview.width * widthFraction;
    final h = preview.height * heightFraction;
    final cx = preview.width * centerX;
    final cy = preview.height * centerY;
    return Rect.fromLTWH(cx - w / 2, cy - h / 2, w, h);
  }

  /// This box drawn on a layout turned a quarter clockwise over a portrait
  /// preview (the phone on its side, top to the left, R53), as fractions of
  /// that portrait preview.
  GuideBox get onPortraitPreview => GuideBox(
    widthFraction: heightFraction,
    heightFraction: widthFraction,
    centerX: 1 - centerY,
    centerY: centerX,
  );

  @override
  List<Object?> get props => [widthFraction, heightFraction, centerX, centerY];
}
