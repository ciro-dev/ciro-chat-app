import 'dart:math' as math;
import 'dart:typed_data';

import 'package:equatable/equatable.dart';

import 'bar_gauge_reader.dart';
import 'ocr_snapshot.dart';
import 'pixel_source.dart';

/// One frame's fuel gauge (R48, R54): how full, in eighths of a tank, and
/// where the needle, or a bar's lit part, is in the upright crop's pixels.
class GaugeCandidate extends Equatable {
  const GaugeCandidate({required this.eighths, required this.needleBox});

  /// 0 (E) to 8 (F).
  final int eighths;

  /// For the mark on the photo (R39): the needle, or a bar's lit part. Not
  /// part of equality: the stabilizer compares the level only.
  final IntRect needleBox;

  @override
  List<Object?> get props => [eighths];

  @override
  String toString() => 'GaugeCandidate($eighths/8)';
}

/// Reads a fuel gauge marked E and F, without a model (R48, FR-048). A bar
/// gauge is tried first ([BarGaugeReader], R54): its lit part is bright and
/// would pass for a needle. Otherwise, a needle gauge:
///
/// 1. **Marks**: single-glyph `E` and `F` elements of similar height, 2 to 12
///    glyph heights apart, on about one row or one column. A `½` or `1/2`
///    is used as a check.
/// 2. **Region**: a square of 1.6 × |EF| around their midpoint, sampled at
///    most [maxRegionPx] wide.
/// 3. **Needle**: the largest long, thin group of red or orange pixels, or of
///    bright pixels when no red group is needle-shaped, leaving out the
///    glyphs.
/// 4. **Pivot**: where the needle's axis crosses the perpendicular bisector
///    of E–F. When the needle lies almost along the bisector (near ½), the
///    crossing is unreliable, so the pivot is placed on the bisector from
///    the needle's length instead (see [_nearHalf]).
/// 5. **Level**: the tip's angle between E and F around the pivot, less
///    [_margin], rounded down to an eighth (FR-048).
///
/// Pure and synchronous; it runs on the step 1 crop already in memory.
class GaugeReader {
  const GaugeReader._();

  /// The needle search runs on at most this many pixels a side.
  static const int maxRegionPx = 160;

  static const double _regionSide = 1.6;
  static const double _maxHeightRatio = 1.5;
  static const double _minApart = 2;

  /// 16 since R54: on the 2026-12-19 car the bar gauge's E and F were about
  /// 12 glyph heights apart.
  static const double _maxApart = 16;

  /// The E–F line may lean this much off a row or a column.
  static const double _maxLean = 30 * math.pi / 180;

  static const double _minAxisRatio = 4;
  static const double _minNeedleLength = 0.35;
  static const int _minNeedlePixels = 8;

  /// The pivot is this far from E (and F), in |EF|: 0.5 for a half circle,
  /// about 1 for a 60° sweep.
  static const double _minRadius = 0.45;
  static const double _maxRadius = 1.6;

  /// Below this angle between the needle and the bisector, [_nearHalf].
  static const double _nearParallel = 12 * math.pi / 180;

  /// A needle reaches about this share of the way from the pivot to the
  /// marks.
  static const double _needleToRadius = 0.85;

  static const double _minHalfSweep = 20 * math.pi / 180;
  static const double _maxHalfSweep = 100 * math.pi / 180;

  /// A tip this far past E or F (in tanks) is not the needle.
  static const double _overshoot = 0.15;

  /// The `½` must sit at 0.5 ± this.
  static const double _halfTolerance = 0.1;

  /// Eighths taken off the level before rounding down (FR-048: never fuller
  /// than it is). On the 2026-12-19 iPhone frame a needle at E read 1/8
  /// even rounded strictly down: the letters sit about 7–8° wider than the
  /// ticks. So a needle on a mark reads the eighth below it, and a mark is
  /// read once the tip is half an eighth past it; 8/8 needs it past F.
  static const double _margin = 0.5;

  static GaugeCandidate? read(OcrSnapshot snapshot, PixelSource pixels) {
    if (pixels.width < 8 || pixels.height < 8) return null;
    final glyphs = _elements(snapshot);
    final pair = _pair(glyphs);
    if (pair == null) return null;
    final (eBox, fBox) = pair;
    final bar = BarGaugeReader.read(pixels, eBox, fBox, [
      for (final g in glyphs) g.box,
    ]);
    if (bar != null) return bar;
    final e = _V(eBox.centerX, eBox.centerY);
    final f = _V(fBox.centerX, fBox.centerY);
    final mid = (e + f) * 0.5;
    final dist = (f - e).length;
    final halfBox = _half(glyphs, mid, dist);
    final half = halfBox == null ? null : _V(halfBox.centerX, halfBox.centerY);

    final needle = _findNeedle(pixels, mid, dist, [
      eBox,
      fBox,
      ?halfBox,
    ], (eBox.height + fBox.height) / 2);
    if (needle == null) return null;

    final u = (f - e).unit;
    final n = _V(-u.y, u.x); // along the bisector
    final crossing = needle.dir.cross(n).abs();

    _V pivot;
    _V tip;
    if (crossing >= math.sin(_nearParallel)) {
      // c + t·d = mid + s·n  →  t = −((c − mid) × n) / (d × n)
      final t = -(needle.center - mid).cross(n) / needle.dir.cross(n);
      pivot = needle.center + needle.dir * t;
      final r = (pivot - e).length / dist;
      if (r < _minRadius || r > _maxRadius) return null;
      tip = (needle.a - pivot).length >= (needle.b - pivot).length
          ? needle.a
          : needle.b;
    } else {
      (pivot, tip) = _nearHalf(needle, mid, n, dist, half);
    }

    final level = _level(pivot, e, mid, n, tip, half: half);
    if (level == null) return null;
    if (level < -_overshoot || level > 1 + _overshoot) return null;
    if (half != null) {
      final h = _level(pivot, e, mid, n, half, half: half);
      if (h == null || (h - 0.5).abs() > _halfTolerance) return null;
    }
    // The level is between −0.15 and 1.15 here, so the result is clamped.
    // The 1e-9 only absorbs floating-point noise.
    final eighths = (level * 8 - _margin + 1e-9).floor().clamp(0, 8);
    return GaugeCandidate(eighths: eighths, needleBox: needle.box);
  }

  static List<OcrElement> _elements(OcrSnapshot s) => [
    for (final l in s.lines)
      if (l.elements.isEmpty) OcrElement(l.text, l.box) else ...l.elements,
  ];

  /// The closest E–F pair that looks like a gauge's marks.
  static (IntRect, IntRect)? _pair(List<OcrElement> glyphs) {
    final es = [
      for (final g in glyphs)
        if (g.text.trim() == 'E' && g.box.height > 0) g.box,
    ];
    final fs = [
      for (final g in glyphs)
        if (g.text.trim() == 'F' && g.box.height > 0) g.box,
    ];
    (IntRect, IntRect)? best;
    var bestDist = double.infinity;
    for (final e in es) {
      for (final f in fs) {
        final he = e.height.toDouble();
        final hf = f.height.toDouble();
        if (math.max(he, hf) / math.min(he, hf) > _maxHeightRatio) continue;
        final h = (he + hf) / 2;
        final dx = (f.centerX - e.centerX).abs();
        final dy = (f.centerY - e.centerY).abs();
        final d = math.sqrt(dx * dx + dy * dy);
        if (d < _minApart * h || d > _maxApart * h) continue;
        final a = math.atan2(dy, dx);
        if (math.min(a, math.pi / 2 - a) > _maxLean) continue;
        if (d < bestDist) {
          bestDist = d;
          best = (e, f);
        }
      }
    }
    return best;
  }

  /// A `½` near the marks, if one was read.
  static IntRect? _half(List<OcrElement> glyphs, _V mid, double dist) {
    IntRect? best;
    var bestDist = double.infinity;
    for (final g in glyphs) {
      final t = g.text.trim();
      if (t != '½' && t != '1/2') continue;
      final d = (_V(g.box.centerX, g.box.centerY) - mid).length;
      if (d <= dist && d < bestDist) {
        bestDist = d;
        best = g.box;
      }
    }
    return best;
  }

  static _Needle? _findNeedle(
    PixelSource px,
    _V mid,
    double dist,
    List<IntRect> glyphs,
    double glyphHeight,
  ) {
    final side = _regionSide * dist;
    final x0 = math.max(0, (mid.x - side / 2).floor());
    final y0 = math.max(0, (mid.y - side / 2).floor());
    final x1 = math.min(px.width, (mid.x + side / 2).ceil());
    final y1 = math.min(px.height, (mid.y + side / 2).ceil());
    final rw = x1 - x0;
    final rh = y1 - y0;
    if (rw < 8 || rh < 8) return null;
    final scale = math.max(1.0, math.max(rw, rh) / maxRegionPx);
    final gw = (rw / scale).floor();
    final gh = (rh / scale).floor();
    final red = Uint8List(gw * gh);
    final bright = Uint8List(gw * gh);
    for (var gy = 0; gy < gh; gy++) {
      final y = math.min(y1 - 1, y0 + ((gy + 0.5) * scale).floor());
      for (var gx = 0; gx < gw; gx++) {
        final x = math.min(x1 - 1, x0 + ((gx + 0.5) * scale).floor());
        final rgb = px.rgbAt(x, y);
        final r = (rgb >> 16) & 0xFF;
        final g = (rgb >> 8) & 0xFF;
        final b = rgb & 0xFF;
        final mx = math.max(r, math.max(g, b));
        final mn = math.min(r, math.min(g, b));
        final v = mx / 255;
        final i = gy * gw + gx;
        if (v >= 0.8) bright[i] = 1;
        if (mx == 0 || v < 0.35 || (mx - mn) / mx < 0.45) continue;
        // Hue −25° to 45°: red to orange.
        final c = (mx - mn).toDouble();
        double hue;
        if (mx == r) {
          hue = 60 * (((g - b) / c) % 6);
        } else if (mx == g) {
          hue = 60 * ((b - r) / c + 2);
        } else {
          hue = 60 * ((r - g) / c + 4);
        }
        if (hue <= 45 || hue >= 335) red[i] = 1;
      }
    }
    // Leave out the glyphs, with a margin.
    final pad = 0.2 * glyphHeight;
    for (final box in glyphs) {
      final gx0 = math.max(0, ((box.left - pad - x0) / scale).floor());
      final gy0 = math.max(0, ((box.top - pad - y0) / scale).floor());
      final gx1 = math.min(gw, ((box.right + pad - x0) / scale).ceil());
      final gy1 = math.min(gh, ((box.bottom + pad - y0) / scale).ceil());
      for (var gy = gy0; gy < gy1; gy++) {
        for (var gx = gx0; gx < gx1; gx++) {
          red[gy * gw + gx] = 0;
          bright[gy * gw + gx] = 0;
        }
      }
    }
    final minLength = _minNeedleLength * dist / scale;
    final found =
        _largestNeedle(red, gw, gh, minLength) ??
        _largestNeedle(bright, gw, gh, minLength);
    if (found == null) return null;
    _V toCrop(_V g) => _V(x0 + (g.x + 0.5) * scale, y0 + (g.y + 0.5) * scale);
    return _Needle(
      center: toCrop(found.center),
      dir: found.dir,
      a: toCrop(found.a),
      b: toCrop(found.b),
      box: IntRect(
        (x0 + found.minX * scale).floor(),
        (y0 + found.minY * scale).floor(),
        (x0 + (found.maxX + 1) * scale).ceil(),
        (y0 + (found.maxY + 1) * scale).ceil(),
      ),
    );
  }

  /// The largest 8-connected group of [mask] that is long and thin, in grid
  /// pixels.
  static _Group? _largestNeedle(
    Uint8List mask,
    int w,
    int h,
    double minLength,
  ) {
    final seen = Uint8List(w * h);
    final queue = Int32List(w * h);
    var end = 0;
    _Group? best;
    for (var start = 0; start < mask.length; start++) {
      if (mask[start] == 0 || seen[start] == 1) continue;
      final from = end;
      seen[start] = 1;
      queue[end++] = start;
      for (var q = from; q < end; q++) {
        final i = queue[q];
        final x = i % w;
        final y = i ~/ w;
        for (var dy = -1; dy <= 1; dy++) {
          final ny = y + dy;
          if (ny < 0 || ny >= h) continue;
          for (var dx = -1; dx <= 1; dx++) {
            final nx = x + dx;
            if (nx < 0 || nx >= w) continue;
            final j = ny * w + nx;
            if (mask[j] == 1 && seen[j] == 0) {
              seen[j] = 1;
              queue[end++] = j;
            }
          }
        }
      }
      final size = end - from;
      if (size < _minNeedlePixels || (best != null && size <= best.size)) {
        continue;
      }
      final g = _Group.of(queue, from, end, w);
      if (g.ratio >= _minAxisRatio && g.length >= minLength) best = g;
    }
    return best;
  }

  /// Near ½ the needle runs almost along the bisector, so its crossing with
  /// it is unreliable. The pivot is then on the bisector, as far from E and
  /// F as the needle's length suggests, on the side away from the tip. The
  /// tip is the end on the `½`'s side when one was read, otherwise the end
  /// that puts the other end nearest that pivot.
  static (_V, _V) _nearHalf(
    _Needle needle,
    _V mid,
    _V n,
    double dist,
    _V? half,
  ) {
    final len = (needle.b - needle.a).length;
    final r = (len / _needleToRadius).clamp(0.5 * dist, _maxRadius * dist);
    final d = math.sqrt(math.max(0, r * r - dist * dist / 4));
    (_V, _V) guess(_V tip, _V tail) {
      final s = (tip - tail).dot(n) >= 0 ? 1.0 : -1.0;
      return (mid - n * (s * d), tip);
    }

    if (half != null) {
      final s = (half - mid).dot(n) >= 0 ? 1.0 : -1.0;
      final nA = n * s;
      final aAhead = (needle.a - mid).dot(nA) >= (needle.b - mid).dot(nA);
      return aAhead ? (mid - nA * d, needle.a) : (mid - nA * d, needle.b);
    }
    final (pa, ta) = guess(needle.a, needle.b);
    final (pb, tb) = guess(needle.b, needle.a);
    return (needle.b - pa).length <= (needle.a - pb).length
        ? (pa, ta)
        : (pb, tb);
  }

  /// Where [x] sits between E (0) and F (1) around [pivot], along the sweep
  /// that passes the arc's middle. `null` for a sweep no gauge has.
  static double? _level(_V pivot, _V e, _V mid, _V n, _V x, {_V? half}) {
    final toMid = mid - pivot;
    final _V midDir;
    if (toMid.length > 0.05 * (e - mid).length * 2) {
      midDir = toMid.unit;
    } else {
      // The pivot is on E–F (a half circle): the arc is on the `½`'s side,
      // or else on the side of x. A tip just past E or F then falls on the
      // wrong side and reads a hair inside the sweep: never fuller.
      final side = half ?? x;
      midDir = (side - pivot).dot(n) >= 0 ? n : n * -1;
    }
    final te = (e - pivot).angle;
    final signedHalf = _wrap(midDir.angle - te);
    final halfSweep = signedHalf.abs();
    if (halfSweep < _minHalfSweep || halfSweep > _maxHalfSweep) return null;
    final sign = signedHalf >= 0 ? 1.0 : -1.0;
    final sweep = 2 * halfSweep;
    var a = ((x - pivot).angle - te) * sign;
    a %= 2 * math.pi;
    if (a <= sweep) return a / sweep;
    final past = a - sweep;
    final before = 2 * math.pi - a;
    return past < before ? a / sweep : -before / sweep;
  }

  static double _wrap(double a) {
    var r = a % (2 * math.pi);
    if (r > math.pi) r -= 2 * math.pi;
    return r;
  }
}

class _Needle {
  const _Needle({
    required this.center,
    required this.dir,
    required this.a,
    required this.b,
    required this.box,
  });

  final _V center;

  /// Unit vector along the needle.
  final _V dir;

  /// Its two ends.
  final _V a;
  final _V b;
  final IntRect box;
}

/// A connected group's shape, by its principal axes.
class _Group {
  const _Group({
    required this.size,
    required this.center,
    required this.dir,
    required this.ratio,
    required this.length,
    required this.a,
    required this.b,
    required this.minX,
    required this.minY,
    required this.maxX,
    required this.maxY,
  });

  factory _Group.of(Int32List idx, int from, int to, int w) {
    final n = to - from;
    var sx = 0.0;
    var sy = 0.0;
    var minX = 1 << 30;
    var minY = 1 << 30;
    var maxX = -1;
    var maxY = -1;
    for (var k = from; k < to; k++) {
      final x = idx[k] % w;
      final y = idx[k] ~/ w;
      sx += x;
      sy += y;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }
    final mx = sx / n;
    final my = sy / n;
    var cxx = 0.0;
    var cyy = 0.0;
    var cxy = 0.0;
    for (var k = from; k < to; k++) {
      final dx = idx[k] % w - mx;
      final dy = idx[k] ~/ w - my;
      cxx += dx * dx;
      cyy += dy * dy;
      cxy += dx * dy;
    }
    // A pixel's own spread (1/12) keeps one-pixel-wide lines finite.
    cxx = cxx / n + 1 / 12;
    cyy = cyy / n + 1 / 12;
    cxy /= n;
    final tr = cxx + cyy;
    final disc = math.sqrt(math.max(0, tr * tr / 4 - (cxx * cyy - cxy * cxy)));
    final l1 = tr / 2 + disc;
    final l2 = math.max(1e-9, tr / 2 - disc);
    _V dir;
    if (cxy.abs() > 1e-9) {
      dir = _V(cxy, l1 - cxx).unit;
    } else {
      dir = cxx >= cyy ? const _V(1, 0) : const _V(0, 1);
    }
    var tMin = double.infinity;
    var tMax = -double.infinity;
    for (var k = from; k < to; k++) {
      final t = (idx[k] % w - mx) * dir.x + (idx[k] ~/ w - my) * dir.y;
      if (t < tMin) tMin = t;
      if (t > tMax) tMax = t;
    }
    final c = _V(mx, my);
    return _Group(
      size: n,
      center: c,
      dir: dir,
      ratio: math.sqrt(l1 / l2),
      length: tMax - tMin,
      a: c + dir * tMin,
      b: c + dir * tMax,
      minX: minX,
      minY: minY,
      maxX: maxX,
      maxY: maxY,
    );
  }

  final int size;
  final _V center;
  final _V dir;
  final double ratio;
  final double length;
  final _V a;
  final _V b;
  final int minX;
  final int minY;
  final int maxX;
  final int maxY;
}

class _V {
  const _V(this.x, this.y);

  final double x;
  final double y;

  _V operator +(_V o) => _V(x + o.x, y + o.y);
  _V operator -(_V o) => _V(x - o.x, y - o.y);
  _V operator *(double k) => _V(x * k, y * k);

  double dot(_V o) => x * o.x + y * o.y;
  double cross(_V o) => x * o.y - y * o.x;
  double get length => math.sqrt(x * x + y * y);
  double get angle => math.atan2(y, x);

  _V get unit {
    final l = length;
    return l == 0 ? this : _V(x / l, y / l);
  }
}
