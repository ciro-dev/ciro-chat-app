import 'dart:math' as math;
import 'dart:typed_data';

/// Radix-2 FFT on plain `Float64List`s, for the photo check (R47). Pure Dart,
/// so it runs in an isolate with no plugin.
class Fft {
  Fft._();

  static bool isPowerOfTwo(int n) => n > 0 && (n & (n - 1)) == 0;

  /// In-place forward transform of [re] + i·[im] (same power-of-two length).
  static void transform(Float64List re, Float64List im) {
    final n = re.length;
    if (im.length != n || !isPowerOfTwo(n)) {
      throw ArgumentError('FFT length must be a power of two: $n');
    }
    // Bit-reversal permutation.
    for (var i = 1, j = 0; i < n; i++) {
      var bit = n >> 1;
      for (; (j & bit) != 0; bit >>= 1) {
        j ^= bit;
      }
      j ^= bit;
      if (i < j) {
        final tr = re[i];
        re[i] = re[j];
        re[j] = tr;
        final ti = im[i];
        im[i] = im[j];
        im[j] = ti;
      }
    }
    for (var len = 2; len <= n; len <<= 1) {
      final angle = -2 * math.pi / len;
      final wr = math.cos(angle);
      final wi = math.sin(angle);
      final half = len >> 1;
      for (var start = 0; start < n; start += len) {
        var cr = 1.0;
        var ci = 0.0;
        for (var k = 0; k < half; k++) {
          final a = start + k;
          final b = a + half;
          final xr = re[b] * cr - im[b] * ci;
          final xi = re[b] * ci + im[b] * cr;
          re[b] = re[a] - xr;
          im[b] = im[a] - xi;
          re[a] += xr;
          im[a] += xi;
          final nr = cr * wr - ci * wi;
          ci = cr * wi + ci * wr;
          cr = nr;
        }
      }
    }
  }

  /// The power spectrum `|X|²` of a real signal.
  static Float64List power(Float64List signal) {
    final re = Float64List.fromList(signal);
    final im = Float64List(signal.length);
    transform(re, im);
    final out = Float64List(signal.length);
    for (var i = 0; i < out.length; i++) {
      out[i] = re[i] * re[i] + im[i] * im[i];
    }
    return out;
  }

  /// The 2D power spectrum `|X|²` of a real `size × size` image stored row
  /// by row; index `v * size + u` (u across, v down), DC at 0.
  static Float64List power2d(Float64List image, int size) {
    if (image.length != size * size || !isPowerOfTwo(size)) {
      throw ArgumentError('2D FFT needs a power-of-two square: $size');
    }
    final re = Float64List.fromList(image);
    final im = Float64List(size * size);
    final rowRe = Float64List(size);
    final rowIm = Float64List(size);
    // Rows.
    for (var y = 0; y < size; y++) {
      final o = y * size;
      for (var x = 0; x < size; x++) {
        rowRe[x] = re[o + x];
        rowIm[x] = im[o + x];
      }
      transform(rowRe, rowIm);
      for (var x = 0; x < size; x++) {
        re[o + x] = rowRe[x];
        im[o + x] = rowIm[x];
      }
    }
    // Columns.
    for (var x = 0; x < size; x++) {
      for (var y = 0; y < size; y++) {
        rowRe[y] = re[y * size + x];
        rowIm[y] = im[y * size + x];
      }
      transform(rowRe, rowIm);
      for (var y = 0; y < size; y++) {
        re[y * size + x] = rowRe[y];
        im[y * size + x] = rowIm[y];
      }
    }
    final out = Float64List(size * size);
    for (var i = 0; i < out.length; i++) {
      out[i] = re[i] * re[i] + im[i] * im[i];
    }
    return out;
  }
}
