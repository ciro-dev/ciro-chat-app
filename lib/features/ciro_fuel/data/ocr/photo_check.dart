import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:image/image.dart' as img;

import 'fft.dart';
import 'ocr_snapshot.dart' show IntRect;
import 'raw_frame.dart';

/// The luma (brightness) plane of a camera frame, in buffer pixels.
class LumaPlane {
  const LumaPlane(this.bytes, this.width, this.height, this.stride);

  /// NV21 already starts with its Y plane. BGRA is turned into luma
  /// (BT.601 weights).
  factory LumaPlane.of(RawFrame f) {
    if (f.format == FrameFormat.nv21) {
      return LumaPlane(f.bytes, f.width, f.height, f.bytesPerRow);
    }
    final out = Uint8List(f.width * f.height);
    for (var y = 0; y < f.height; y++) {
      final row = y * f.bytesPerRow;
      final o = y * f.width;
      for (var x = 0; x < f.width; x++) {
        final i = row + x * 4;
        out[o + x] =
            (29 * f.bytes[i] + 150 * f.bytes[i + 1] + 77 * f.bytes[i + 2]) >> 8;
      }
    }
    return LumaPlane(out, f.width, f.height, f.width);
  }

  final Uint8List bytes;
  final int width;
  final int height;
  final int stride;

  int at(int x, int y) => bytes[y * stride + x];

  /// A lossless one-channel PNG, for the lab's `frame_luma.png` (R47): the
  /// JPEG loses the pattern the check looks for.
  Uint8List toPng() {
    final image = img.Image(width: width, height: height, numChannels: 1);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        image.setPixelR(x, y, at(x, y));
      }
    }
    return img.encodePng(image);
  }

  /// Reads back [toPng]'s output (the lab set, T329).
  static LumaPlane fromPng(Uint8List png) {
    final image = img.decodePng(png);
    if (image == null) throw const FormatException('not a PNG');
    final out = Uint8List(image.width * image.height);
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        out[y * image.width + x] = image.getPixel(x, y).r.toInt();
      }
    }
    return LumaPlane(out, image.width, image.height, image.width);
  }
}

/// The photo check's verdict on one locked frame (R47).
class PhotoCheckResult extends Equatable {
  const PhotoCheckResult({
    required this.suspected,
    required this.usablePatches,
    required this.gridPatches,
    required this.bandRatio,
    this.peakRatios = const [],
  });

  /// No check ran (switched off, or it failed).
  static const none = PhotoCheckResult(
    suspected: false,
    usablePatches: 0,
    gridPatches: 0,
    bandRatio: 0,
  );

  /// The frame looks like a photo of a screen.
  final bool suspected;

  /// Patches outside the guide box with enough detail to judge.
  final int usablePatches;

  /// Usable patches whose spectrum has a sharp, isolated peak.
  final int gridPatches;

  /// The rolling-shutter band score of the whole frame.
  final double bandRatio;

  /// Each usable patch's peak score, for the lab page.
  final List<double> peakRatios;

  double get gridShare => usablePatches == 0 ? 0 : gridPatches / usablePatches;

  Map<String, Object> toJson() => {
    'suspected': suspected,
    'usablePatches': usablePatches,
    'gridPatches': gridPatches,
    'gridShare': gridShare,
    'bandRatio': bandRatio,
    'peakRatios': peakRatios,
    't1': PhotoCheck.t1,
    't2': PhotoCheck.t2,
  };

  @override
  List<Object?> get props => [
    suspected,
    usablePatches,
    gridPatches,
    bandRatio,
    peakRatios,
  ];

  @override
  String toString() =>
      'PhotoCheckResult(suspected: $suspected, grid: $gridPatches/'
      '$usablePatches, band: ${bandRatio.toStringAsFixed(1)})';
}

/// Looks for signs that the camera is pointed at a screen (R47, FR-090):
///
/// 1. **A screen's pixel grid around the display.** Patches outside the
///    guide box (the car's plastic, the pump's housing) are checked for a
///    sharp, isolated peak in their 2D spectrum. A screen's grid, and the
///    moiré it makes with the camera's own, gives one; plastic, leather and
///    metal don't. A real digital dashboard has its grid only inside the box,
///    so it isn't taken for a photo.
/// 2. **Rolling-shutter bands.** A screen dimmed by PWM shows regular bands
///    across the whole frame.
///
/// Suspected when at least half of the usable patches have a grid, or when
/// one has a grid and the bands are strong. Fewer than
/// [minUsablePatches] usable patches is no evidence: not suspected.
///
/// Runs on the raw frame (the JPEG loses the pattern), in an isolate, once
/// per lock. The thresholds are first values: the lab set (T324, T329) sets
/// them.
class PhotoCheck {
  PhotoCheck._();

  static const patchSize = 128;
  static const maxPatches = 8;
  static const minUsablePatches = 3;

  /// Patches keep this far from the guide box.
  static const boxMargin = 8;

  /// Below this luma spread a patch is too flat to judge (a dark corner).
  static const minPatchStd = 3.0;

  /// Grid periods looked for, in pixels.
  static const gridMinPeriod = 2.5;
  static const gridMaxPeriod = 24.0;

  /// How far along its own direction a peak's background is measured, in
  /// bins: an edge's spectrum is a line through the centre, a grid's is a
  /// point.
  static const radialStep = 3;

  /// A patch has a grid when its peak score reaches this. Smoothed random
  /// texture scores up to about 7; a fine screen grid 100 or more, a coarse
  /// moiré as strong as the texture around it 10–50 (synthetic set,
  /// `photo_check_test.dart`). A false alarm costs an honest driver a
  /// review, so the margin is kept wide.
  static const t1 = 12.0;

  /// Rolling-shutter band periods, in rows. Mains flicker (100/120 Hz) gives
  /// longer bands and stays out.
  static const bandMinPeriod = 8;
  static const bandMaxPeriod = 150;

  /// The bands count when their score reaches this. Rows of noise or plain
  /// texture score up to about 9.5; clear bands 100 or more.
  static const t2 = 20.0;

  /// [inspect] in an isolate, on [full]'s luma. A frame too small for one
  /// patch has nothing to judge.
  static Future<PhotoCheckResult> run(RawFrame full, IntRect crop) async {
    if (full.width < patchSize || full.height < patchSize) {
      return PhotoCheckResult.none;
    }
    return Isolate.run(() => inspect(LumaPlane.of(full), crop));
  }

  static PhotoCheckResult inspect(LumaPlane luma, IntRect crop) {
    final patches = _patchesOutside(luma, crop);
    final peaks = <double>[];
    for (final p in patches) {
      peaks.add(patchPeakRatio(luma, p.$1, p.$2));
    }
    final grid = peaks.where((r) => r >= t1).length;
    final band = bandRatio(luma);
    final usable = peaks.length;
    final suspected =
        usable >= minUsablePatches &&
        (grid * 2 >= usable || (grid >= 1 && band >= t2));
    return PhotoCheckResult(
      suspected: suspected,
      usablePatches: usable,
      gridPatches: grid,
      bandRatio: band,
      peakRatios: peaks,
    );
  }

  /// Up to [maxPatches] usable patch corners outside the box, spread over
  /// the frame.
  static List<(int, int)> _patchesOutside(LumaPlane l, IntRect crop) {
    const s = patchSize;
    final usable = <(int, int)>[];
    for (var y = 0; y + s <= l.height; y += s) {
      for (var x = 0; x + s <= l.width; x += s) {
        final touches =
            x < crop.right + boxMargin &&
            x + s > crop.left - boxMargin &&
            y < crop.bottom + boxMargin &&
            y + s > crop.top - boxMargin;
        if (touches) continue;
        if (_std(l, x, y) < minPatchStd) continue;
        usable.add((x, y));
      }
    }
    if (usable.length <= maxPatches) return usable;
    return [
      for (var i = 0; i < maxPatches; i++)
        usable[(i * usable.length / maxPatches).floor()],
    ];
  }

  static double _std(LumaPlane l, int x0, int y0) {
    var sum = 0;
    var sq = 0;
    // Every other pixel is enough to tell a flat patch.
    var n = 0;
    for (var y = y0; y < y0 + patchSize; y += 2) {
      final row = y * l.stride;
      for (var x = x0; x < x0 + patchSize; x += 2) {
        final v = l.bytes[row + x];
        sum += v;
        sq += v * v;
        n++;
      }
    }
    final mean = sum / n;
    return math.sqrt(math.max(0, sq / n - mean * mean));
  }

  static Float64List _hann(int n) => Float64List.fromList([
    for (var i = 0; i < n; i++) 0.5 - 0.5 * math.cos(2 * math.pi * i / (n - 1)),
  ]);

  /// The strongest isolated peak of one patch's spectrum, over its
  /// background: the median of its ring, or the spectrum a few bins in and
  /// out along its own direction, whichever is higher.
  static double patchPeakRatio(LumaPlane l, int x0, int y0) {
    const n = patchSize;
    final w = _hann(n);
    final img = Float64List(n * n);
    var mean = 0.0;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        mean += l.at(x0 + x, y0 + y);
      }
    }
    mean /= n * n;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        img[y * n + x] = (l.at(x0 + x, y0 + y) - mean) * w[x] * w[y];
      }
    }
    final p = Fft.power2d(img, n);

    // 3 × 3 average: steadies the noise floor; a peak keeps most of its power.
    final s = Float64List(n * n);
    for (var v = 0; v < n; v++) {
      for (var u = 0; u < n; u++) {
        var sum = 0.0;
        for (var dv = -1; dv <= 1; dv++) {
          final vv = (v + dv) & (n - 1);
          for (var du = -1; du <= 1; du++) {
            sum += p[vv * n + ((u + du) & (n - 1))];
          }
        }
        s[v * n + u] = sum / 9;
      }
    }

    int signed(int i) => i < n ~/ 2 ? i : i - n;
    double at(int fu, int fv) => s[(fv & (n - 1)) * n + (fu & (n - 1))];

    // Ring medians over the half plane.
    const maxRing = n ~/ 2;
    final rings = List.generate(maxRing + 1, (_) => <double>[]);
    for (var v = 0; v < n; v++) {
      final fv = signed(v);
      for (var u = 0; u < n; u++) {
        final fu = signed(u);
        if (fv < 0 || (fv == 0 && fu <= 0)) continue;
        final r = math.sqrt(fu * fu + fv * fv).round();
        if (r <= maxRing) rings[r].add(s[v * n + u]);
      }
    }
    final ringMedian = Float64List(maxRing + 1);
    for (var r = 0; r <= maxRing; r++) {
      final list = rings[r]..sort();
      ringMedian[r] = list.isEmpty ? 0 : list[list.length ~/ 2];
    }

    final rMin = (n / gridMaxPeriod).ceil();
    final rMax = (n / gridMinPeriod).floor();
    var best = 0.0;
    for (var fv = 0; fv <= rMax; fv++) {
      for (var fu = -rMax; fu <= rMax; fu++) {
        // Pure row patterns (fu == 0) are rolling-shutter bands, which
        // flickering lights also make in a real scene: the band check
        // judges them, not this one.
        if (fu == 0) continue;
        if (fv == 0 && fu < 0) continue;
        final rr = math.sqrt(fu * fu + fv * fv);
        final r = rr.round();
        if (r < rMin || r > rMax) continue;
        final value = at(fu, fv);
        var isMax = true;
        for (var dv = -1; dv <= 1 && isMax; dv++) {
          for (var du = -1; du <= 1; du++) {
            if ((du != 0 || dv != 0) && at(fu + du, fv + dv) > value) {
              isMax = false;
              break;
            }
          }
        }
        if (!isMax) continue;
        final inner = (rr - radialStep) / rr;
        final outer = (rr + radialStep) / rr;
        final background = math.max(
          ringMedian[r],
          math.max(
            at((fu * inner).round(), (fv * inner).round()),
            at((fu * outer).round(), (fv * outer).round()),
          ),
        );
        if (background <= 0) continue;
        final ratio = value / background;
        if (ratio > best) best = ratio;
      }
    }
    return best;
  }

  /// The strongest regular band across the frame's rows, over the local
  /// background of its spectrum.
  static double bandRatio(LumaPlane l) {
    final h = l.height;
    if (h < bandMaxPeriod) return 0;
    final means = Float64List(h);
    for (var y = 0; y < h; y++) {
      final row = y * l.stride;
      var sum = 0;
      var count = 0;
      for (var x = 0; x < l.width; x += 2) {
        sum += l.bytes[row + x];
        count++;
      }
      means[y] = sum / count;
    }
    // High-pass: remove the scene's slow changes (a moving average).
    final prefix = Float64List(h + 1);
    for (var y = 0; y < h; y++) {
      prefix[y + 1] = prefix[y] + means[y];
    }
    const half = bandMaxPeriod ~/ 2;
    var n = 1;
    while (n < h) {
      n <<= 1;
    }
    final signal = Float64List(n);
    final w = _hann(h);
    for (var y = 0; y < h; y++) {
      final a = math.max(0, y - half);
      final b = math.min(h, y + half + 1);
      final avg = (prefix[b] - prefix[a]) / (b - a);
      signal[y] = (means[y] - avg) * w[y];
    }
    final p = Fft.power(signal);
    final s = Float64List(n ~/ 2);
    for (var k = 1; k < n ~/ 2 - 1; k++) {
      s[k] = (p[k - 1] + p[k] + p[k + 1]) / 3;
    }
    final kMin = (n / bandMaxPeriod).ceil();
    final kMax = math.min(n ~/ 2 - 2, (n / bandMinPeriod).floor());
    var best = 0.0;
    for (var k = kMin; k <= kMax; k++) {
      if (s[k] < s[k - 1] || s[k] < s[k + 1]) continue;
      final around = <double>[
        for (var j = k - 12; j <= k + 12; j++)
          if ((j - k).abs() > 2 && j >= 1 && j < n ~/ 2 - 1) s[j],
      ]..sort();
      if (around.isEmpty) continue;
      final median = around[around.length ~/ 2];
      if (median <= 0) continue;
      final ratio = s[k] / median;
      if (ratio > best) best = ratio;
    }
    return best;
  }
}
