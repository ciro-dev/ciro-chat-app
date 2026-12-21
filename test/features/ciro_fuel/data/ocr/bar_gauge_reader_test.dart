import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/bar_gauge_reader.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/gauge_reader.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_snapshot.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/pixel_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

const _face = 0x101820;
const _unlit = 0x2050A0;
const _lit = 0x80D8F8;
const _white = 0xF0F0F0;

/// A synthetic bar gauge in a 400 × 300 crop (R54): a band below E and F,
/// straight or sagging like an arc, lit from E by arc length.
class _Bar {
  const _Bar({
    this.e = (80, 100),
    this.f = (320, 100),
    this.from = -0.05,
    this.to = 1.05,
    this.s0 = 0.2,
    this.sag = 0,
  });

  /// Like the 2026-12-19 car: an arc that sags under the marks.
  static const _Bar arc = _Bar(from: -0.1, to: 1.08, s0: 0.12, sag: 0.18);

  /// An upright gauge: E below F, the band to their right.
  static const _Bar upright = _Bar(e: (100, 260), f: (100, 40));

  final (double, double) e;
  final (double, double) f;
  final double from;
  final double to;
  final double s0;
  final double sag;

  /// The band's thickness, in |EF|.
  double get thick => 0.12;

  static const int w = 400;
  static const int h = 300;

  double get _dist {
    final (ex, ey) = e;
    final (fx, fy) = f;
    return math.sqrt((fx - ex) * (fx - ex) + (fy - ey) * (fy - ey));
  }

  /// The band's middle at [t].
  double centre(double t) {
    final u = (t - from) / (to - from);
    return s0 + sag * 4 * u * (1 - u);
  }

  (double, double) _point(double t, double s) {
    final (ex, ey) = e;
    final (fx, fy) = f;
    final d = _dist;
    final ux = (fx - ex) / d;
    final uy = (fy - ey) / d;
    return (ex + (ux * t - uy * s) * d, ey + (uy * t + ux * s) * d);
  }

  (double, double) _frame(int x, int y) {
    final (ex, ey) = e;
    final (fx, fy) = f;
    final d = _dist;
    final ux = (fx - ex) / d;
    final uy = (fy - ey) / d;
    final px = x - ex;
    final py = y - ey;
    return ((px * ux + py * uy) / d, (-px * uy + py * ux) / d);
  }

  /// How far along the band [t] is, by length: 0 at its start, 1 at its end.
  double fraction(double t) {
    double length(double a, double b) {
      var total = 0.0;
      var (x0, y0) = _point(a, centre(a));
      for (var k = 1; k <= 400; k++) {
        final tt = a + (b - a) * k / 400;
        final (x, y) = _point(tt, centre(tt));
        total += math.sqrt((x - x0) * (x - x0) + (y - y0) * (y - y0));
        x0 = x;
        y0 = y;
      }
      return total;
    }

    return length(from, t) / length(from, to);
  }

  IntRect glyph((double, double) c) {
    final (x, y) = c;
    return IntRect(
      (x - 7).round(),
      (y - 10).round(),
      (x + 7).round(),
      (y + 10).round(),
    );
  }

  OcrSnapshot marks() =>
      OcrSnapshot([OcrLine('E', glyph(e)), OcrLine('F', glyph(f))]);

  /// [level] by length from E; `null` for a bar with nothing lit. With
  /// [segments], the band is in that many blocks with gaps between them,
  /// lit whole.
  RgbImage draw(
    double? level, {
    int lit = _lit,
    int unlit = _unlit,
    bool litFromF = false,
    bool ticks = false,
    bool icon = false,
    int? segments,
  }) {
    final img = RgbImage(w, h)..fill(_face);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final (t, s) = _frame(x, y);
        if (t < from || t > to) continue;
        final mid = centre(t);
        if ((s - mid).abs() <= thick / 2) {
          var along = fraction(t);
          if (litFromF) along = 1 - along;
          bool on;
          if (segments != null) {
            // Blocks with gaps between them, a quarter of a block wide.
            const gap = 0.25;
            final pitch = 1 / (segments - gap);
            final u = (t - from) / (to - from) / pitch;
            if (u - u.floor() > 1 - gap) continue;
            on = level != null && (u.floor() + 1) / segments <= level + 1e-9;
          } else {
            on = level != null && along <= level;
          }
          img.set(x, y, on ? lit : unlit);
        } else if (ticks && s > mid + thick / 2 && s < mid + thick / 2 + 0.05) {
          for (final q in const [0.25, 0.5, 0.75]) {
            if ((fraction(t) - q).abs() < 0.006) img.set(x, y, _white);
          }
        } else if (icon &&
            s < mid - thick / 2 - 0.03 &&
            s > mid - thick / 2 - 0.15 &&
            t > 0.44 &&
            t < 0.56) {
          img.set(x, y, _white);
        }
      }
    }
    for (final c in [e, f]) {
      final b = glyph(c);
      for (var y = b.top; y < b.bottom; y++) {
        for (var x = b.left; x < b.right; x++) {
          img.set(x, y, _white);
        }
      }
    }
    return img;
  }

  GaugeCandidate? read(RgbImage image) => GaugeReader.read(marks(), image);
}

/// The step 1 frame of the 2026-12-19 iPhone test, from the screen
/// recording: 150 × 80, the gauge lit to its ¼ tick.
RgbImage _fixture() {
  final png = img.decodePng(
    File(
      'test/features/ciro_fuel/data/ocr/fixtures/gauge/'
      'bar_quarter_2026-12-19.png',
    ).readAsBytesSync(),
  )!;
  final px = Uint32List(png.width * png.height);
  for (var y = 0; y < png.height; y++) {
    for (var x = 0; x < png.width; x++) {
      final p = png.getPixel(x, y);
      px[y * png.width + x] =
          (p.r.toInt() << 16) | (p.g.toInt() << 8) | p.b.toInt();
    }
  }
  return RgbImage(png.width, png.height, px);
}

void main() {
  group('the 2026-12-19 car (R54)', () {
    // Measured on the fixture: the letters' ink, one pixel wider.
    const e = IntRect(27, 40, 34, 48);
    const f = IntRect(109, 39, 116, 47);

    test('reads ¼ (2/8) and marks the lit part', () {
      final c = GaugeReader.read(
        OcrSnapshot([OcrLine('E', e), OcrLine('F', f)]),
        _fixture(),
      );
      expect(c?.eighths, 2);
      // The lit part runs from the bar's start under E to the ¼ tick.
      expect(c!.needleBox.left, lessThan(26));
      expect(c.needleBox.right, inInclusiveRange(44, 52));
    });

    test('OCR boxes a little off, and the frame at 2×, still read ¼', () {
      IntRect shift(IntRect b, int dx, int dy) =>
          IntRect(b.left + dx, b.top + dy, b.right + dx, b.bottom + dy);
      for (final (dx, dy) in const [(-2, 0), (2, 0), (0, -2), (0, 2)]) {
        final c = GaugeReader.read(
          OcrSnapshot([OcrLine('E', shift(e, dx, dy)), OcrLine('F', f)]),
          _fixture(),
        );
        expect(c?.eighths, 2, reason: 'E moved ($dx, $dy)');
      }
      final small = _fixture();
      final big = RgbImage(small.width * 2, small.height * 2);
      for (var y = 0; y < big.height; y++) {
        for (var x = 0; x < big.width; x++) {
          big.set(x, y, small.rgbAt(x ~/ 2, y ~/ 2));
        }
      }
      IntRect twice(IntRect b) =>
          IntRect(b.left * 2, b.top * 2, b.right * 2, b.bottom * 2);
      expect(
        GaugeReader.read(
          OcrSnapshot([OcrLine('E', twice(e)), OcrLine('F', twice(f))]),
          big,
        )?.eighths,
        2,
      );
    });

    test('the dial numbers and units read around it change nothing', () {
      final c = GaugeReader.read(
        OcrSnapshot([
          OcrLine('E', e),
          OcrLine('F', f),
          const OcrLine('0', IntRect(10, 32, 17, 39)),
          const OcrLine('220', IntRect(118, 31, 139, 39)),
          const OcrLine('km/h', IntRect(59, 2, 82, 10)),
        ]),
        _fixture(),
      );
      expect(c?.eighths, 2);
    });
  });

  group('a straight bar', () {
    const bar = _Bar();

    for (final (level, eighths) in const [
      (0.125, 1),
      (0.25, 2),
      (0.5, 4),
      (0.75, 6),
      (0.875, 7),
      // Between marks: rounded down.
      (0.3125, 2),
      (0.6875, 5),
    ]) {
      test('lit to $level reads $eighths/8', () {
        expect(bar.read(bar.draw(level))?.eighths, eighths);
      });
    }

    test('an end a little short of a mark reads the mark', () {
      // 1.88 eighths: within 0.2 of ¼.
      expect(bar.read(bar.draw(0.235))?.eighths, 2);
      // 1.6 eighths: rounded down.
      expect(bar.read(bar.draw(0.2))?.eighths, 1);
    });

    test('the mark is the lit part', () {
      final c = bar.read(bar.draw(0.5))!;
      // The band runs from x = 68 to 332; half of it ends near x = 200.
      expect(c.needleBox.left, inInclusiveRange(60, 72));
      expect(c.needleBox.right, inInclusiveRange(192, 210));
      expect(c.needleBox.top, greaterThan(110));
    });

    test('nothing lit, all lit, or lit from F: no reading', () {
      expect(bar.read(bar.draw(null)), isNull);
      expect(bar.read(bar.draw(1)), isNull);
      expect(bar.read(bar.draw(0.25, litFromF: true)), isNull);
    });

    test('a darker lit part is not a fill from E', () {
      expect(bar.read(bar.draw(0.5, lit: 0x102850)), isNull);
    });

    test('too little colour between lit and unlit: no reading', () {
      expect(bar.read(bar.draw(0.5, lit: 0x3060B0)), isNull);
    });

    test('without E and F nothing is read', () {
      expect(GaugeReader.read(const OcrSnapshot([]), bar.draw(0.5)), isNull);
    });

    test('a band that stops halfway to F is not a gauge', () {
      const half = _Bar(to: 0.5);
      expect(
        BarGaugeReader.read(
          half.draw(0.5),
          half.glyph(half.e),
          half.glyph(half.f),
          const [],
        ),
        isNull,
      );
    });
  });

  group('an arc with ticks and a pump icon, like the 2026-12-19 car', () {
    const bar = _Bar.arc;

    for (final (level, eighths) in const [
      (0.125, 1),
      (0.25, 2),
      (0.375, 3),
      (0.5, 4),
      (0.625, 5),
      (0.875, 7),
    ]) {
      test('lit to $level reads $eighths/8', () {
        expect(
          bar.read(bar.draw(level, ticks: true, icon: true))?.eighths,
          eighths,
        );
      });
    }
  });

  test('an upright gauge, E below F', () {
    const bar = _Bar.upright;
    expect(bar.read(bar.draw(0.25))?.eighths, 2);
    expect(bar.read(bar.draw(0.625))?.eighths, 5);
  });

  test('a bar in eight blocks, lit whole', () {
    const bar = _Bar();
    for (final k in [1, 3, 6]) {
      expect(
        bar.read(bar.draw(k / 8, segments: 8))?.eighths,
        k,
        reason: '$k blocks',
      );
    }
  });
}
