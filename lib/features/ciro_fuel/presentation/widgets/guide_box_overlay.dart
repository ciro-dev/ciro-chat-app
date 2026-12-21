import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/services/guide_box.dart';
import 'fuel_style.dart';

/// Shades the camera view outside the [box] lightly and draws the prototype's
/// corner brackets on it: white while reading, [FuelColors.detect] once locked
/// (FR-020, FR-023). With [cluster], a faint instrument cluster is drawn in
/// the box to line the dashboard up with (R53).
class GuideBoxOverlay extends StatelessWidget {
  const GuideBoxOverlay({
    super.key,
    required this.box,
    this.locked = false,
    this.cluster = false,
  });

  final GuideBox box;
  final bool locked;
  final bool cluster;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ExcludeSemantics(
        child: CustomPaint(
          size: Size.infinite,
          painter: GuideBoxPainter(box: box, locked: locked),
          foregroundPainter: cluster ? ClusterOutlinePainter(box: box) : null,
        ),
      ),
    );
  }
}

/// A generic instrument cluster in the guide box (R53): the housing, two
/// dials with their ticks, and the display between them. It shows how far
/// to stand so the whole cluster, fuel gauge included, fits; cars differ,
/// so it is faint and only a guide.
class ClusterOutlinePainter extends CustomPainter {
  ClusterOutlinePainter({required this.box});

  final GuideBox box;

  static const Color color = Color(0x73FFFFFF);

  @override
  void paint(Canvas canvas, Size size) {
    final r = box.toRect(size);
    if (r.isEmpty) return;
    final w = r.width;
    final h = r.height;
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    final housing = Rect.fromLTRB(
      r.left + 0.04 * w,
      r.top + 0.08 * h,
      r.right - 0.04 * w,
      r.bottom - 0.08 * h,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(housing, Radius.circular(0.28 * h)),
      line,
    );

    final radius = math.min(0.3 * h, 0.16 * w);
    for (final cx in [r.left + 0.23 * w, r.right - 0.23 * w]) {
      _dial(canvas, Offset(cx, r.center.dy), radius, line);
    }

    final display = Rect.fromCenter(
      center: Offset(r.center.dx, r.center.dy + 0.1 * h),
      width: 0.22 * w,
      height: 0.3 * h,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(display, Radius.circular(0.05 * h)),
      line,
    );
  }

  /// A 270° dial open at the bottom, with nine ticks.
  static void _dial(Canvas canvas, Offset c, double radius, Paint line) {
    const start = 0.75 * math.pi;
    const sweep = 1.5 * math.pi;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: radius),
      start,
      sweep,
      false,
      line,
    );
    for (var i = 0; i <= 8; i++) {
      final a = start + sweep * i / 8;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(c + dir * (radius * 0.8), c + dir * radius, line);
    }
  }

  @override
  bool shouldRepaint(ClusterOutlinePainter old) => old.box != box;
}

class GuideBoxPainter extends CustomPainter {
  GuideBoxPainter({required this.box, required this.locked});

  final GuideBox box;
  final bool locked;

  Color get bracketColor => locked ? FuelColors.detect : Colors.white;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = box.toRect(size);
    final rrect = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(ScannerCornersPainter.defaultRadius),
    );
    final dim = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(rrect);
    canvas.drawPath(dim, Paint()..color = const Color(0x55000000));

    canvas.save();
    canvas.translate(rect.left, rect.top);
    ScannerCornersPainter(color: bracketColor).paint(canvas, rect.size);
    canvas.restore();
  }

  @override
  bool shouldRepaint(GuideBoxPainter old) =>
      old.box != box || old.locked != locked;
}

/// The four rounded corner brackets of a camera frame, ported from the
/// prototype's `scanner_corners_painter.dart` (research R33). Paints in the
/// box's own coordinates, `Offset.zero & size`.
class ScannerCornersPainter extends CustomPainter {
  const ScannerCornersPainter({
    this.color = Colors.white,
    this.strokeWidth = 3.5,
    this.cornerLength = 34,
    this.radius = defaultRadius,
  });

  static const double defaultRadius = 14;

  final Color color;
  final double strokeWidth;
  final double cornerLength;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final w = size.width;
    final h = size.height;
    final len = cornerLength;
    final r = radius;

    canvas
      ..drawPath(
        Path()
          ..moveTo(0, len)
          ..lineTo(0, r)
          ..quadraticBezierTo(0, 0, r, 0)
          ..lineTo(len, 0),
        paint,
      )
      ..drawPath(
        Path()
          ..moveTo(w - len, 0)
          ..lineTo(w - r, 0)
          ..quadraticBezierTo(w, 0, w, r)
          ..lineTo(w, len),
        paint,
      )
      ..drawPath(
        Path()
          ..moveTo(0, h - len)
          ..lineTo(0, h - r)
          ..quadraticBezierTo(0, h, r, h)
          ..lineTo(len, h),
        paint,
      )
      ..drawPath(
        Path()
          ..moveTo(w - len, h)
          ..lineTo(w - r, h)
          ..quadraticBezierTo(w, h, w, h - r)
          ..lineTo(w, h - len),
        paint,
      );
  }

  @override
  bool shouldRepaint(ScannerCornersPainter old) =>
      old.color != color ||
      old.strokeWidth != strokeWidth ||
      old.cornerLength != cornerLength ||
      old.radius != radius;
}
