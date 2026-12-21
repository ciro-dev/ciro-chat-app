import 'dart:math' as math;
import 'dart:typed_data';

import 'gauge_reader.dart';
import 'ocr_snapshot.dart';
import 'pixel_source.dart';

/// Reads a bar fuel gauge: a band from E to F, straight or curved, lit from
/// E up to the level (R54, FR-048). Like [GaugeReader], it needs no model:
///
/// 1. **Grid**: the crop is sampled in the E–F frame: `t` along E→F (0 at E,
///    1 at F) from −0.2 to 1.2, and `s` across it, ±0.45 × |EF|. Text boxes
///    are left out.
/// 2. **Band**: in each `t` column, the runs of cells that stand out from the
///    background (25th percentile of brightness). The best smooth chain of
///    them, one per column, gives a quadratic `s(t)`, fitted with
///    outliers left out. The band is the columns on it around its middle,
///    with no gap wider than two columns. It must run from E to F, end
///    inside the grid, and be found in most of its columns, as a band 0.05
///    to 0.25 × |EF| thick.
/// 3. **Lit part**: the colour along the band's middle. The split between
///    its two colours must be clear (a colour distance of at least
///    [_minStep]), the E side the brighter, and at least 80 % of each side
///    on its side's colour.
/// 4. **Level**: the lit length over the band's length, along the curve.
///    It is rounded down to an eighth, except that an end up to [_snap] of
///    an eighth short of a mark reads that mark: bars light whole segments
///    or stop on a tick, and the end is measured to about a pixel.
///
/// `null` when there is no such band or its level isn't clear: an empty or
/// a full bar has no split, so the driver picks (FR-045).
class BarGaugeReader {
  const BarGaugeReader._();

  static const double _tFrom = -0.2;
  static const double _tTo = 1.2;
  static const int _bins = 56;
  static const double _sMax = 0.45;
  static const int _slots = 36;

  static const double _minThickness = 0.05;
  static const double _maxThickness = 0.25;

  /// The band's chain skips at most this many columns at a time, and moves
  /// at most [_maxStep] across a column.
  static const int _maxSkip = 6;
  static const double _maxStep = 0.05;

  /// Columns missing between two parts of the band, at most: the gap
  /// between a bar's blocks. A dial's ring past its end is farther.
  static const int _maxGap = 2;

  /// Share of the columns between the band's ends where it must be found.
  static const double _minCoverage = 0.6;

  /// The band must start before this `t` and end after 1 − this.
  static const double _endSlack = 0.15;

  /// The two colours must be at least this far apart (RGB distance), and
  /// the E side this much brighter (luma).
  static const double _minStep = 45;
  static const double _minBrighter = 25;
  static const double _minAgree = 0.8;

  /// Eighths: an end this close below a mark reads the mark.
  static const double _snap = 0.2;

  static GaugeCandidate? read(
    PixelSource px,
    IntRect eBox,
    IntRect fBox,
    List<IntRect> textBoxes,
  ) {
    final ex = eBox.centerX.toDouble();
    final ey = eBox.centerY.toDouble();
    final dx = fBox.centerX - ex;
    final dy = fBox.centerY - ey;
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist < 8) return null;
    final frame = _Frame(ex, ey, dx / dist, dy / dist, dist);

    // Text is left out; boxes much taller than the marks are a line read
    // across something, not a glyph, so they stay in.
    final glyph = (eBox.height + fBox.height) / 2;
    final pad = 0.2 * glyph;
    final skip = [
      for (final b in textBoxes)
        if (b.height <= 3 * glyph) b,
    ];
    bool inText(int x, int y) {
      for (final b in skip) {
        if (x >= b.left - pad &&
            x < b.right + pad &&
            y >= b.top - pad &&
            y < b.bottom + pad) {
          return true;
        }
      }
      return false;
    }

    // 1. The grid: brightness (the largest channel) per cell.
    const dt = (_tTo - _tFrom) / _bins;
    const ds = 2 * _sMax / _slots;
    final value = Float64List(_bins * _slots);
    final valid = Uint8List(_bins * _slots);
    for (var i = 0; i < _bins; i++) {
      final t = _tFrom + (i + 0.5) * dt;
      for (var j = 0; j < _slots; j++) {
        final s = -_sMax + (j + 0.5) * ds;
        var sum = 0.0;
        var n = 0;
        for (final (a, b) in _quarters) {
          final (x, y) = frame.at(t + a * dt, s + b * ds);
          final xi = x.round();
          final yi = y.round();
          if (xi < 0 || yi < 0 || xi >= px.width || yi >= px.height) continue;
          if (inText(xi, yi)) continue;
          final rgb = px.rgbAt(xi, yi);
          sum += math.max(
            (rgb >> 16) & 0xFF,
            math.max((rgb >> 8) & 0xFF, rgb & 0xFF),
          );
          n++;
        }
        if (n == 0) continue;
        value[i * _slots + j] = sum / n;
        valid[i * _slots + j] = 1;
      }
    }
    final seen = [
      for (var k = 0; k < value.length; k++)
        if (valid[k] == 1) value[k],
    ]..sort();
    if (seen.length < value.length ~/ 2) return null;
    final bg = seen[(0.25 * (seen.length - 1)).round()];
    final hi = seen[(0.97 * (seen.length - 1)).round()];
    if (hi - bg < 60) return null;
    final threshold = bg + math.max(40, 0.35 * (hi - bg));

    // 2. The band: runs of standing-out cells in each column.
    final all = List.generate(_bins, (_) => <_Run>[]);
    for (var i = 0; i < _bins; i++) {
      var start = -1;
      for (var j = 0; j <= _slots; j++) {
        final on =
            j < _slots &&
            valid[i * _slots + j] == 1 &&
            value[i * _slots + j] >= threshold;
        if (on && start < 0) start = j;
        if (!on && start >= 0) {
          all[i].add(_Run(-_sMax + start * ds, -_sMax + j * ds));
          start = -1;
        }
      }
    }
    final runs = [
      for (final column in all)
        [
          for (final r in column)
            if (r.thickness >= _minThickness * 0.5 &&
                r.thickness <= _maxThickness * 1.5)
              r,
        ],
    ];
    final ts = [for (var i = 0; i < _bins; i++) _tFrom + (i + 0.5) * dt];
    // The best smooth chain of runs, then a quadratic through it. A dial's
    // ring or redline next to the band makes a chain of its own, shorter.
    final chain = _longestChain(runs);
    if (chain.length < 3) return null;
    final fit = _robustFit(chain, ts);
    if (fit == null) return null;
    final thick = _median([for (final r in chain.values) r.thickness]);
    if (thick < _minThickness || thick > _maxThickness) return null;
    final tolerance = math.max(0.035, 0.5 * thick);
    // A column holds the band when a run there is on the curve with the
    // band's thickness, or covers the curve (the band merged with a tick or
    // an icon next to it).
    bool holdsBand(int i) {
      final s = fit.at(ts[i]);
      for (final r in all[i]) {
        if ((r.center - s).abs() <= tolerance &&
            (r.thickness - thick).abs() <= 0.5 * thick) {
          return true;
        }
        if (r.from <= s - 0.4 * thick && r.to >= s + 0.4 * thick) return true;
      }
      return false;
    }

    final onCurve = {
      for (var i = 0; i < _bins; i++)
        if (holdsBand(i)) i,
    };
    if (onCurve.length < 3) return null;
    // From its middle out, across gaps of at most [_maxGap] columns (between
    // a bar's blocks).
    final centreColumn = onCurve.reduce(
      (a, b) => (ts[b] - 0.5).abs() < (ts[a] - 0.5).abs() ? b : a,
    );
    int reach(int from, int step) {
      var at = from;
      for (;;) {
        var k = 1;
        while (k <= _maxGap + 1 && !onCurve.contains(at + step * k)) {
          k++;
        }
        if (k > _maxGap + 1) return at;
        at += step * k;
      }
    }

    final first = reach(centreColumn, -1);
    final last = reach(centreColumn, 1);
    final band = [
      for (var i = first; i <= last; i++)
        if (onCurve.contains(i)) i,
    ];
    // Its ends must be seen: one at the grid's edge may go on past it.
    if (first == 0 || last == _bins - 1) return null;
    final tStart = _tFrom + first * dt;
    final tEnd = _tFrom + (last + 1) * dt;
    if (tStart > _endSlack || tEnd < 1 - _endSlack) return null;
    if (band.length < _minCoverage * (last - first + 1)) return null;
    final bandThick = thick;

    // 3. The colour along the band's middle, column by column. A column
    //    whose middle doesn't stand out is a gap between blocks: left out.
    final colours = <(double, _Rgb)>[];
    for (final i in band) {
      final s = fit.at(ts[i]);
      final samples = <_Rgb>[];
      for (final a in const [-0.33, 0.0, 0.33]) {
        for (final b in const [-0.3, 0.0, 0.3]) {
          final (x, y) = frame.at(ts[i] + a * dt, s + b * bandThick);
          final xi = x.round();
          final yi = y.round();
          if (xi < 0 || yi < 0 || xi >= px.width || yi >= px.height) continue;
          if (inText(xi, yi)) continue;
          samples.add(_Rgb.of(px.rgbAt(xi, yi)));
        }
      }
      if (samples.isEmpty) continue;
      final c = _Rgb.median(samples);
      if (c.value < threshold) continue;
      colours.add((ts[i], c));
    }
    final n = colours.length;
    if (n < 3) return null;
    var best = -1;
    var bestScore = 0.0;
    var sum = const _Rgb(0, 0, 0);
    var total = const _Rgb(0, 0, 0);
    for (final (_, c) in colours) {
      total = total + c;
    }
    for (var k = 1; k < n; k++) {
      sum = sum + colours[k - 1].$2;
      final left = sum * (1 / k);
      final right = (total - sum) * (1 / (n - k));
      final d = left - right;
      final score = k * (n - k) / n * d.dot(d);
      if (score > bestScore) {
        bestScore = score;
        best = k;
      }
    }
    if (best < 1) return null;
    var left = const _Rgb(0, 0, 0);
    for (var k = 0; k < best; k++) {
      left = left + colours[k].$2;
    }
    left = left * (1 / best);
    final right = (total - left * best.toDouble()) * (1 / (n - best));
    final step = left - right;
    final stepLength = math.sqrt(step.dot(step));
    if (stepLength < _minStep) return null;
    if (left.luma - right.luma < _minBrighter) return null;
    final middle = (left + right) * 0.5;
    final side = [for (final (_, c) in colours) (c - middle).dot(step)];
    var agreeLeft = 0;
    for (var k = 0; k < best; k++) {
      if (side[k] > 0) agreeLeft++;
    }
    var agreeRight = 0;
    for (var k = best; k < n; k++) {
      if (side[k] < 0) agreeRight++;
    }
    if (agreeLeft < _minAgree * best || agreeRight < _minAgree * (n - best)) {
      return null;
    }

    // 4. Where the lit part ends, between the last lit column and the next.
    final (tA, _) = colours[best - 1];
    final (tB, _) = colours[best];
    final pA = side[best - 1];
    final pB = side[best];
    final tLit = pA > 0 && pB < 0
        ? tA + (tB - tA) * pA / (pA - pB)
        : (tA + tB) / 2;
    final whole = frame.length(fit, tStart, tEnd);
    if (whole <= 0) return null;
    final level = frame.length(fit, tStart, tLit) / whole;
    final eighths = (level * 8 + _snap).floor().clamp(0, 8);

    var x0 = double.infinity;
    var y0 = double.infinity;
    var x1 = -double.infinity;
    var y1 = -double.infinity;
    for (var k = 0; k <= 16; k++) {
      final t = tStart + (tLit - tStart) * k / 16;
      for (final b in [-0.5, 0.5]) {
        final (x, y) = frame.at(t, fit.at(t) + b * bandThick);
        x0 = math.min(x0, x);
        y0 = math.min(y0, y);
        x1 = math.max(x1, x);
        y1 = math.max(y1, y);
      }
    }
    return GaugeCandidate(
      eighths: eighths,
      needleBox: IntRect(
        x0.floor().clamp(0, px.width),
        y0.floor().clamp(0, px.height),
        x1.ceil().clamp(0, px.width),
        y1.ceil().clamp(0, px.height),
      ),
    );
  }

  static const _quarters = [
    (-0.25, -0.25),
    (0.25, -0.25),
    (-0.25, 0.25),
    (0.25, 0.25),
  ];

  /// The best chain of runs, one per column, where each run is near the
  /// last (at most [_maxStep] a column) and about as thick. A run counts 1;
  /// a skipped column costs ½ and a jump of [_maxStep] ¼, growing with its
  /// square, so the band beats a row of icons next to it that is a column
  /// longer but reached by a jump.
  static Map<int, _Run> _longestChain(List<List<_Run>> runs) {
    final score = [for (final c in runs) List.filled(c.length, 0.0)];
    final back = [
      for (final c in runs) List<(int, int)?>.filled(c.length, null),
    ];
    (int, int)? end;
    var endScore = 0.0;
    for (var i = 0; i < runs.length; i++) {
      for (var k = 0; k < runs[i].length; k++) {
        final r = runs[i][k];
        var best = 1.0;
        (int, int)? from;
        for (var j = math.max(0, i - _maxSkip - 1); j < i; j++) {
          for (var m = 0; m < runs[j].length; m++) {
            final q = runs[j][m];
            final jump = (r.center - q.center).abs();
            if (jump > _maxStep * (i - j)) continue;
            final ratio = r.thickness / q.thickness;
            if (ratio < 0.5 || ratio > 2) continue;
            final cost =
                0.5 * (i - j - 1) + 0.25 * math.pow(jump / _maxStep, 2);
            final s = score[j][m] + 1 - cost;
            if (s > best) {
              best = s;
              from = (j, m);
            }
          }
        }
        score[i][k] = best;
        back[i][k] = from;
        if (best > endScore) {
          endScore = best;
          end = (i, k);
        }
      }
    }
    final chain = <int, _Run>{};
    for (var at = end; at != null;) {
      final (i, k) = at;
      chain[i] = runs[i][k];
      at = back[i][k];
    }
    return chain;
  }

  /// A quadratic through the picked runs, refitted without the ones far
  /// from it.
  static _Quadratic? _robustFit(Map<int, _Run> picked, List<double> ts) {
    var keep = picked.keys.toList();
    _Quadratic? fit;
    for (var round = 0; round < 5; round++) {
      fit = _Quadratic.fit([for (final i in keep) (ts[i], picked[i]!.center)]);
      if (fit == null) return null;
      final residuals = [
        for (final i in keep) (picked[i]!.center - fit.at(ts[i])).abs(),
      ];
      final limit = math.max(0.03, 2.5 * _median(residuals));
      final next = [
        for (final i in keep)
          if ((picked[i]!.center - fit.at(ts[i])).abs() <= limit) i,
      ];
      if (next.length == keep.length) break;
      if (next.length < 3) return null;
      keep = next;
    }
    return fit;
  }

  static double _median(List<double> xs) {
    if (xs.isEmpty) return 0;
    final s = [...xs]..sort();
    final m = s.length ~/ 2;
    return s.length.isOdd ? s[m] : (s[m - 1] + s[m]) / 2;
  }
}

/// The E–F frame: `t` along E→F and `s` across it, both in |EF|.
class _Frame {
  const _Frame(this.ex, this.ey, this.ux, this.uy, this.dist);

  final double ex;
  final double ey;
  final double ux;
  final double uy;
  final double dist;

  (double, double) at(double t, double s) =>
      (ex + (ux * t - uy * s) * dist, ey + (uy * t + ux * s) * dist);

  /// The curve's length from [a] to [b], in pixels.
  double length(_Quadratic q, double a, double b) {
    const steps = 64;
    var total = 0.0;
    var (px, py) = at(a, q.at(a));
    for (var k = 1; k <= steps; k++) {
      final t = a + (b - a) * k / steps;
      final (x, y) = at(t, q.at(t));
      total += math.sqrt((x - px) * (x - px) + (y - py) * (y - py));
      px = x;
      py = y;
    }
    return total;
  }
}

class _Run {
  const _Run(this.from, this.to);

  /// Its two edges across the band, in |EF|.
  final double from;
  final double to;

  double get center => (from + to) / 2;
  double get thickness => to - from;
}

/// `s = a + b·t + c·t²`.
class _Quadratic {
  const _Quadratic(this.a, this.b, this.c);

  final double a;
  final double b;
  final double c;

  double at(double t) => a + b * t + c * t * t;

  /// Least squares; `null` for too few or degenerate points.
  static _Quadratic? fit(List<(double, double)> points) {
    if (points.length < 3) return null;
    // Normal equations for [1, t, t²].
    var s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0, s4 = 0.0;
    var y0 = 0.0, y1 = 0.0, y2 = 0.0;
    for (final (t, y) in points) {
      final t2 = t * t;
      s0 += 1;
      s1 += t;
      s2 += t2;
      s3 += t2 * t;
      s4 += t2 * t2;
      y0 += y;
      y1 += y * t;
      y2 += y * t2;
    }
    final det =
        s0 * (s2 * s4 - s3 * s3) -
        s1 * (s1 * s4 - s3 * s2) +
        s2 * (s1 * s3 - s2 * s2);
    if (det.abs() < 1e-12) return null;
    final a =
        (y0 * (s2 * s4 - s3 * s3) -
            s1 * (y1 * s4 - s3 * y2) +
            s2 * (y1 * s3 - s2 * y2)) /
        det;
    final b =
        (s0 * (y1 * s4 - s3 * y2) -
            y0 * (s1 * s4 - s3 * s2) +
            s2 * (s1 * y2 - y1 * s2)) /
        det;
    final c =
        (s0 * (s2 * y2 - y1 * s3) -
            s1 * (s1 * y2 - y1 * s2) +
            y0 * (s1 * s3 - s2 * s2)) /
        det;
    return _Quadratic(a, b, c);
  }
}

class _Rgb {
  const _Rgb(this.r, this.g, this.b);

  factory _Rgb.of(int rgb) => _Rgb(
    ((rgb >> 16) & 0xFF).toDouble(),
    ((rgb >> 8) & 0xFF).toDouble(),
    (rgb & 0xFF).toDouble(),
  );

  /// Channel by channel, so a tick or a speck doesn't move it.
  factory _Rgb.median(List<_Rgb> xs) => _Rgb(
    BarGaugeReader._median([for (final x in xs) x.r]),
    BarGaugeReader._median([for (final x in xs) x.g]),
    BarGaugeReader._median([for (final x in xs) x.b]),
  );

  final double r;
  final double g;
  final double b;

  double get luma => 0.299 * r + 0.587 * g + 0.114 * b;

  /// The largest channel.
  double get value => math.max(r, math.max(g, b));

  _Rgb operator +(_Rgb o) => _Rgb(r + o.r, g + o.g, b + o.b);
  _Rgb operator -(_Rgb o) => _Rgb(r - o.r, g - o.g, b - o.b);
  _Rgb operator *(double k) => _Rgb(r * k, g * k, b * k);

  double dot(_Rgb o) => r * o.r + g * o.g + b * o.b;
}
