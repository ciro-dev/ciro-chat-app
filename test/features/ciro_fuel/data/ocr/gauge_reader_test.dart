import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/gauge_reader.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_snapshot.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/pixel_source.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/raw_frame.dart';
import 'package:flutter_test/flutter_test.dart';

const _face = 0x1C1C1C;
const _red = 0xE02020;
const _orange = 0xFF8000;
const _white = 0xF0F0F0;

/// A synthetic needle gauge in a 400 × 300 crop (T340). Angles are in screen
/// coordinates (`atan2(dy, dx)`, y down); [sweep] is the signed turn from E
/// to F.
class _Gauge {
  const _Gauge({
    required this.px,
    required this.py,
    required this.r,
    required this.angE,
    required this.sweep,
  });

  /// Pivot below the marks, E up-left, F up-right: a 90° sweep.
  static const _Gauge flat = _Gauge(
    px: 200,
    py: 220,
    r: 120,
    angE: -3 * math.pi / 4,
    sweep: math.pi / 2,
  );

  /// E below F, pivot to the left: a 90° sweep through the east.
  static const _Gauge upright = _Gauge(
    px: 100,
    py: 150,
    r: 120,
    angE: math.pi / 4,
    sweep: -math.pi / 2,
  );

  /// E and F level with the pivot, the needle sweeping over the top.
  static const _Gauge half = _Gauge(
    px: 200,
    py: 200,
    r: 85,
    angE: math.pi,
    sweep: math.pi,
  );

  final double px;
  final double py;
  final double r;
  final double angE;
  final double sweep;

  static const int w = 400;
  static const int h = 300;

  (double, double) at(double level, double radius) {
    final a = angE + level * sweep;
    return (px + radius * math.cos(a), py + radius * math.sin(a));
  }

  IntRect glyphBox(double level) {
    final (x, y) = at(level, r);
    return IntRect(
      (x - 7).round(),
      (y - 10).round(),
      (x + 7).round(),
      (y + 10).round(),
    );
  }

  OcrSnapshot marks({double? halfAt, String e = 'E', String f = 'F'}) =>
      OcrSnapshot([
        OcrLine(e, glyphBox(0)),
        OcrLine(f, glyphBox(1)),
        if (halfAt != null) OcrLine('½', glyphBox(halfAt)),
      ]);

  RgbImage draw(
    double? level, {
    int needle = _red,
    bool ticks = false,
    double? halfAt,
  }) {
    final img = RgbImage(w, h)..fill(_face);
    // The glyphs are white blocks: the reader must leave them out.
    for (final l in [0.0, 1.0, ?halfAt]) {
      _fillBox(img, glyphBox(l), _white);
    }
    if (ticks) {
      for (var i = 1; i < 8; i++) {
        _line(img, at(i / 8, r * 0.88), at(i / 8, r * 0.98), 1.5, _white);
      }
    }
    if (level != null) {
      _line(img, at(level, r * 0.05), at(level, r * 0.85), 2, needle);
    }
    return img;
  }

  static void _fillBox(RgbImage img, IntRect b, int rgb) {
    for (var y = b.top; y < b.bottom; y++) {
      for (var x = b.left; x < b.right; x++) {
        img.set(x, y, rgb);
      }
    }
  }

  /// A thick segment: every pixel within [halfWidth] of it.
  static void _line(
    RgbImage img,
    (double, double) a,
    (double, double) b,
    double halfWidth,
    int rgb,
  ) {
    final (ax, ay) = a;
    final (bx, by) = b;
    final dx = bx - ax;
    final dy = by - ay;
    final len2 = dx * dx + dy * dy;
    final x0 = (math.min(ax, bx) - halfWidth - 1).floor();
    final x1 = (math.max(ax, bx) + halfWidth + 1).ceil();
    final y0 = (math.min(ay, by) - halfWidth - 1).floor();
    final y1 = (math.max(ay, by) + halfWidth + 1).ceil();
    for (var y = y0; y <= y1; y++) {
      for (var x = x0; x <= x1; x++) {
        final t = (((x - ax) * dx + (y - ay) * dy) / len2).clamp(0.0, 1.0);
        final cx = ax + t * dx - x;
        final cy = ay + t * dy - y;
        if (cx * cx + cy * cy <= halfWidth * halfWidth) img.set(x, y, rgb);
      }
    }
  }
}

int? _read(_Gauge g, double? level, {int needle = _red, bool ticks = false}) =>
    GaugeReader.read(
      g.marks(),
      g.draw(level, needle: needle, ticks: ticks),
    )?.eighths;

void main() {
  group('GaugeReader, red needle, E and F on one row', () {
    // FR-048, never fuller than it is: half an eighth comes off before
    // rounding down. On the 2026-12-19 iPhone frame a needle at E read 1/8
    // even rounded strictly down, because the letters sit wider than the
    // ticks.
    test('on a mark, the needle reads the eighth below it', () {
      expect(_read(_Gauge.flat, 0), 0);
      expect(_read(_Gauge.flat, 0.25), 1);
      expect(_read(_Gauge.flat, 0.5), 3);
      expect(_read(_Gauge.flat, 0.75), 5);
      expect(_read(_Gauge.flat, 1), 7);
    });

    test('a mark is read once the tip is half an eighth past it', () {
      expect(_read(_Gauge.flat, 0.17), 0); // 1.36 eighths − ½
      expect(_read(_Gauge.flat, 0.21), 1); // 1.68 − ½
      expect(_read(_Gauge.flat, 0.67), 4); // 5.36 − ½
      expect(_read(_Gauge.flat, 0.71), 5); // 5.68 − ½
    });

    test('a needle just above E still reads empty', () {
      expect(_read(_Gauge.flat, 0.05), 0);
      expect(_read(_Gauge.flat, 0.12), 0);
    });

    test('full needs the tip half an eighth past F', () {
      expect(_read(_Gauge.flat, 1.03), 7);
      expect(_read(_Gauge.flat, 1.1), 8);
    });

    test('levels between marks', () {
      expect(_read(_Gauge.flat, 0.42), 2); // 3.36 − ½
      expect(_read(_Gauge.flat, 0.6), 4); // 4.8 − ½
      expect(_read(_Gauge.flat, 0.255), 1); // 2.04 − ½
      expect(_read(_Gauge.flat, 0.78), 5); // 6.24 − ½
    });

    test('an orange needle reads like a red one', () {
      expect(_read(_Gauge.flat, 0.755, needle: _orange), 5);
    });

    test('the needle box covers the needle', () {
      final c = GaugeReader.read(_Gauge.flat.marks(), _Gauge.flat.draw(0.25))!;
      for (final along in [0.1, 0.5, 0.8]) {
        final (x, y) = _Gauge.flat.at(0.25, _Gauge.flat.r * along);
        expect(c.needleBox.containsPoint(x, y), isTrue, reason: '$along');
      }
      // Not the whole face.
      expect(c.needleBox.width, lessThan(80));
    });
  });

  group('GaugeReader, other gauges', () {
    test('a white needle on a dark face, with tick marks', () {
      expect(_read(_Gauge.flat, 0.755, needle: _white, ticks: true), 5);
      expect(_read(_Gauge.flat, 0.28, needle: _white, ticks: true), 1);
    });

    test('an upright gauge (E below F)', () {
      expect(_read(_Gauge.upright, 0.255), 1);
      expect(_read(_Gauge.upright, 0.5), 3);
      expect(_read(_Gauge.upright, 0.9), 6);
    });

    test('a half-circle gauge, the pivot between E and F', () {
      expect(_read(_Gauge.half, 0.22), 1);
      expect(_read(_Gauge.half, 0.5), 3);
      expect(_read(_Gauge.half, 0.9), 6);
      // Past F with no `½` read, the arc's side is a guess: the safe one.
      expect(_read(_Gauge.half, 1.1), lessThanOrEqualTo(7));
      final g = _Gauge.half;
      expect(
        GaugeReader.read(
          g.marks(halfAt: 0.5),
          g.draw(1.1, halfAt: 0.5),
        )?.eighths,
        8,
      );
    });
  });

  test('across the sweep, never above ⌊8 × level − ½⌋, at most one under', () {
    for (final (name, g) in [
      ('flat', _Gauge.flat),
      ('upright', _Gauge.upright),
      ('half', _Gauge.half),
    ]) {
      for (var i = 0; i <= 40; i++) {
        final level = i / 40;
        final exact = math.max(0, (level * 8 - 0.5).floor());
        final read = _read(g, level);
        expect(read, isNotNull, reason: '$name at $level');
        expect(
          read,
          inInclusiveRange(exact - 1, exact),
          reason: '$name at $level',
        );
      }
    }
  });

  group('GaugeReader, no reading', () {
    test('no E/F pair', () {
      final g = _Gauge.flat;
      final img = g.draw(0.5);
      expect(GaugeReader.read(OcrSnapshot.empty, img), isNull);
      expect(
        GaugeReader.read(OcrSnapshot([OcrLine('E', g.glyphBox(0))]), img),
        isNull,
      );
      expect(GaugeReader.read(g.marks(f: 'X'), img), isNull);
      // "E" and "F" inside words are not marks.
      expect(GaugeReader.read(g.marks(e: 'ECO', f: 'FUEL'), img), isNull);
    });

    test('marks too close together, or of different heights', () {
      final img = _Gauge.flat.draw(0.5);
      expect(
        GaugeReader.read(
          const OcrSnapshot([
            OcrLine('E', IntRect(100, 100, 114, 120)),
            OcrLine('F', IntRect(120, 100, 134, 120)),
          ]),
          img,
        ),
        isNull,
      );
      expect(
        GaugeReader.read(
          const OcrSnapshot([
            OcrLine('E', IntRect(108, 125, 122, 145)),
            OcrLine('F', IntRect(278, 115, 292, 155)),
          ]),
          img,
        ),
        isNull,
      );
    });

    test('a ½ that sits mid-sweep is accepted', () {
      final g = _Gauge.flat;
      expect(
        GaugeReader.read(
          g.marks(halfAt: 0.5),
          g.draw(0.25, halfAt: 0.5),
        )?.eighths,
        1,
      );
    });

    test('a ½ that does not sit mid-sweep → null', () {
      final g = _Gauge.flat;
      expect(
        GaugeReader.read(g.marks(halfAt: 0.2), g.draw(0.25, halfAt: 0.2)),
        isNull,
      );
    });

    test('no needle', () {
      expect(_read(_Gauge.flat, null), isNull);
      expect(_read(_Gauge.flat, null, ticks: true), isNull);
    });

    test('a white face (no needle stands out)', () {
      final g = _Gauge.flat;
      final img = RgbImage(_Gauge.w, _Gauge.h)..fill(_white);
      expect(GaugeReader.read(g.marks(), img), isNull);
    });
  });

  group('UprightCrop', () {
    // A 3 × 2 BGRA buffer: red, green, blue on top; white, black, gray below.
    final bgra = RawFrame(
      bytes: Uint8List.fromList([
        0, 0, 255, 255, 0, 255, 0, 255, 255, 0, 0, 255, //
        255, 255, 255, 255, 0, 0, 0, 255, 128, 128, 128, 255,
      ]),
      width: 3,
      height: 2,
      bytesPerRow: 12,
      format: FrameFormat.bgra8888,
    );

    test('unturned', () {
      final p = UprightCrop(bgra, 0);
      expect((p.width, p.height), (3, 2));
      expect(p.rgbAt(0, 0), 0xFF0000);
      expect(p.rgbAt(2, 0), 0x0000FF);
      expect(p.rgbAt(2, 1), 0x808080);
    });

    test('turned 90° clockwise: the buffer\'s bottom-left is top-left', () {
      final p = UprightCrop(bgra, 90);
      expect((p.width, p.height), (2, 3));
      expect(p.rgbAt(0, 0), 0xFFFFFF);
      expect(p.rgbAt(1, 0), 0xFF0000);
      expect(p.rgbAt(1, 2), 0x0000FF);
      expect(p.rgbAt(0, 2), 0x808080);
    });

    test('turned 180° and 270°', () {
      expect(UprightCrop(bgra, 180).rgbAt(0, 0), 0x808080);
      final p = UprightCrop(bgra, 270);
      expect(p.rgbAt(0, 0), 0x0000FF);
      expect(p.rgbAt(1, 2), 0xFFFFFF);
    });

    test('NV21 gray converts to gray', () {
      final nv21 = RawFrame(
        bytes: Uint8List.fromList([200, 200, 200, 200, 128, 128]),
        width: 2,
        height: 2,
        bytesPerRow: 2,
        format: FrameFormat.nv21,
      );
      expect(UprightCrop(nv21, 90).rgbAt(1, 1), 0xC8C8C8);
    });
  });
}
