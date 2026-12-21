import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_snapshot.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/photo_check.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/raw_frame.dart';
import 'package:flutter_test/flutter_test.dart';

/// A 768 × 512 frame: 6 × 4 patches, the guide box in the middle leaves the
/// top row, the bottom row and the side columns outside it.
const w = 768;
const h = 512;
const box = IntRect(140, 140, 628, 372);

typedef Shade = double Function(int x, int y);

/// Smoothed random texture, like plastic or leather: no single period.
Shade texture({int seed = 1, double amp = 12}) {
  final rnd = math.Random(seed);
  final raw = Float64List(w * h);
  for (var i = 0; i < raw.length; i++) {
    raw[i] = rnd.nextDouble() - 0.5;
  }
  // Two box blurs of radius 2.
  Float64List blur(Float64List src) {
    final out = Float64List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        var s = 0.0;
        var n = 0;
        for (var dy = -2; dy <= 2; dy++) {
          final yy = y + dy;
          if (yy < 0 || yy >= h) continue;
          for (var dx = -2; dx <= 2; dx++) {
            final xx = x + dx;
            if (xx < 0 || xx >= w) continue;
            s += src[yy * w + xx];
            n++;
          }
        }
        out[y * w + x] = s / n;
      }
    }
    return out;
  }

  final t = blur(blur(raw));
  var sq = 0.0;
  for (final v in t) {
    sq += v * v;
  }
  final scale = amp / math.sqrt(sq / t.length);
  return (x, y) => t[y * w + x] * scale;
}

/// A screen's pixel grid seen by the camera: 3 px across and down, turned
/// a little, as a hand holds the phone.
Shade grid({double period = 3.1, double amp = 6, double turn = 0.03}) {
  final c = math.cos(turn);
  final s = math.sin(turn);
  return (x, y) {
    final u = x * c + y * s;
    final v = -x * s + y * c;
    return amp *
        (math.cos(2 * math.pi * u / period) +
            math.cos(2 * math.pi * v / period));
  };
}

/// Rolling-shutter bands: rows brighter and darker, [period] rows apart.
Shade bands({double period = 30, double amp = 8}) =>
    (x, y) => amp * math.sin(2 * math.pi * y / period);

/// Sensor noise.
Shade noise({int seed = 9, double amp = 2}) {
  final rnd = math.Random(seed);
  final n = Float64List.fromList([
    for (var i = 0; i < w * h; i++) (rnd.nextDouble() - 0.5) * 2 * amp,
  ]);
  return (x, y) => n[y * w + x];
}

LumaPlane frame(
  double base,
  List<Shade> shades, {
  bool Function(int x, int y)? where,
  List<Shade> only = const [],
}) {
  final bytes = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var v = base;
      for (final s in shades) {
        v += s(x, y);
      }
      if (where != null && where(x, y)) {
        for (final s in only) {
          v += s(x, y);
        }
      }
      bytes[y * w + x] = v.round().clamp(0, 255);
    }
  }
  return LumaPlane(bytes, w, h, w);
}

bool insideBox(int x, int y) =>
    x >= box.left && x < box.right && y >= box.top && y < box.bottom;

PhotoCheckResult check(LumaPlane l) {
  final r = PhotoCheck.inspect(l, box);
  // The margins, for tuning (R47).
  // ignore: avoid_print
  print('$r peaks: ${r.peakRatios.map((p) => p.toStringAsFixed(1)).toList()}');
  return r;
}

void main() {
  final plastic = texture();

  test('a 3-px grid over the whole frame → suspected', () {
    final r = check(frame(110, [plastic, grid(), noise()]));
    expect(r.usablePatches, PhotoCheck.maxPatches);
    expect(r.gridPatches, r.usablePatches);
    expect(r.suspected, isTrue);
  });

  test('a faint, finer grid (2.6 px) over the whole frame → suspected', () {
    final r = check(
      frame(110, [plastic, grid(period: 2.6, amp: 2.5, turn: 0.12), noise()]),
    );
    expect(r.suspected, isTrue);
  });

  test('a coarse moiré (14 px) as strong as the content → suspected', () {
    final r = check(
      frame(110, [
        texture(amp: 4),
        grid(period: 14, amp: 6, turn: 0.4),
        noise(),
      ]),
    );
    expect(r.suspected, isTrue);
  });

  test('a coarse moiré drowned in strong texture is missed (known limit)', () {
    final r = check(
      frame(110, [plastic, grid(period: 14, amp: 4, turn: 0.4), noise()]),
    );
    expect(r.suspected, isFalse);
  });

  test('a grid only inside the guide box (a digital dashboard) → not '
      'suspected', () {
    final r = check(
      frame(110, [plastic, noise()], where: insideBox, only: [grid()]),
    );
    expect(r.usablePatches, greaterThanOrEqualTo(PhotoCheck.minUsablePatches));
    expect(r.gridPatches, 0);
    expect(r.suspected, isFalse);
  });

  test('random texture → not suspected, with margin', () {
    for (final seed in [1, 2, 3, 4]) {
      final r = check(frame(110, [texture(seed: seed), noise(seed: seed)]));
      expect(r.suspected, isFalse);
      expect(r.gridPatches, 0);
      for (final p in r.peakRatios) {
        expect(p, lessThan(PhotoCheck.t1 / 1.5));
      }
    }
  });

  test('edges and a seam (no period) → not suspected', () {
    Shade edges() =>
        (x, y) => (x > 300 ? 25.0 : 0.0) + ((x + y) % 200 < 100 ? 15.0 : 0.0);
    final r = check(frame(100, [plastic, edges(), noise()]));
    expect(r.suspected, isFalse);
  });

  test('horizontal bands plus one grid patch → suspected', () {
    final r = check(
      frame(
        110,
        [plastic, bands(), noise()],
        where: (x, y) => x < 128 && y < 128,
        only: [grid()],
      ),
    );
    expect(r.gridPatches, 1);
    expect(r.bandRatio, greaterThanOrEqualTo(PhotoCheck.t2));
    expect(r.suspected, isTrue);
  });

  test('bands alone (a flickering light in a real car) → not suspected', () {
    final r = check(frame(110, [plastic, bands(), noise()]));
    expect(r.gridPatches, 0);
    expect(r.suspected, isFalse);
  });

  test('one periodic patch (an air vent) without bands → not suspected', () {
    final r = check(
      frame(
        110,
        [plastic, noise()],
        where: (x, y) => x < 128 && y < 128,
        only: [grid(period: 9, amp: 10)],
      ),
    );
    expect(r.bandRatio, lessThan(PhotoCheck.t2));
    expect(r.suspected, isFalse);
  });

  test('a flat dark frame (fewer than 3 usable patches) → not suspected', () {
    final r = check(frame(12, const []));
    expect(r.usablePatches, lessThan(PhotoCheck.minUsablePatches));
    expect(r.suspected, isFalse);
  });

  test('a box over the whole frame leaves no patch → not suspected', () {
    final r = PhotoCheck.inspect(
      frame(110, [plastic, grid(), noise()]),
      const IntRect(0, 0, w, h),
    );
    expect(r.usablePatches, 0);
    expect(r.suspected, isFalse);
  });

  test('BGRA luma uses BT.601 weights', () {
    final bytes = Uint8List.fromList([
      // B, G, R, A
      0, 0, 255, 255, //
      0, 255, 0, 255,
      255, 0, 0, 255,
      255, 255, 255, 255,
    ]);
    final l = LumaPlane.of(
      RawFrame(
        bytes: bytes,
        width: 4,
        height: 1,
        bytesPerRow: 16,
        format: FrameFormat.bgra8888,
      ),
    );
    expect(l.bytes, [76, 149, 28, 255]);
  });

  test('NV21 luma is the Y plane as it is', () {
    final bytes = Uint8List.fromList([1, 2, 3, 4, 9, 9, 9, 9, 50, 60]);
    final l = LumaPlane.of(
      RawFrame(
        bytes: bytes,
        width: 2,
        height: 2,
        bytesPerRow: 4,
        format: FrameFormat.nv21,
      ),
    );
    expect(l.at(1, 0), 2);
    expect(l.at(1, 1), 9);
  });
}
