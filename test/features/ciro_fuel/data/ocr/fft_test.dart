import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/fft.dart';
import 'package:flutter_test/flutter_test.dart';

int argMax(Float64List p, {int from = 0, int? to}) {
  var best = from;
  for (var i = from; i < (to ?? p.length); i++) {
    if (p[i] > p[best]) best = i;
  }
  return best;
}

void main() {
  test('a sine lands in its bin, and its mirror', () {
    const n = 64;
    final s = Float64List.fromList([
      for (var i = 0; i < n; i++) math.sin(2 * math.pi * 5 * i / n),
    ]);
    final p = Fft.power(s);
    expect(argMax(p, to: n ~/ 2), 5);
    expect(p[n - 5], closeTo(p[5], 1e-6));
    // All the energy is in the two bins (Parseval: n²/4 each).
    expect(p[5], closeTo(n * n / 4, 1e-6));
    expect(p[3], closeTo(0, 1e-9));
  });

  test('matches a direct DFT', () {
    final rnd = math.Random(7);
    const n = 32;
    final s = Float64List.fromList([
      for (var i = 0; i < n; i++) rnd.nextDouble(),
    ]);
    final p = Fft.power(s);
    for (final k in [0, 1, 7, 16, 31]) {
      var re = 0.0;
      var im = 0.0;
      for (var i = 0; i < n; i++) {
        re += s[i] * math.cos(-2 * math.pi * k * i / n);
        im += s[i] * math.sin(-2 * math.pi * k * i / n);
      }
      expect(p[k], closeTo(re * re + im * im, 1e-9));
    }
  });

  test('a length that is not a power of two is refused', () {
    expect(() => Fft.power(Float64List(48)), throwsArgumentError);
  });

  test('2D: a diagonal grid gives its peak at (u, v)', () {
    const size = 32;
    final img = Float64List(size * size);
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        img[y * size + x] = math.cos(2 * math.pi * (3 * x + 5 * y) / size);
      }
    }
    final p = Fft.power2d(img, size);
    // Peak at u = 3, v = 5 and its mirror (−3, −5).
    var best = 1;
    for (var i = 1; i < p.length; i++) {
      if (p[i] > p[best]) best = i;
    }
    final u = best % size;
    final v = best ~/ size;
    expect({(u, v), (size - u, size - v)}, contains((3, 5)));
    expect(p[5 * size + 3], closeTo(p[(size - 5) * size + (size - 3)], 1e-6));
  });
}
