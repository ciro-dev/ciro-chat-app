import 'package:equatable/equatable.dart';

import 'number_normalizer.dart';
import 'ocr_snapshot.dart';
import 'token_box.dart';

/// What the pump parser found in one frame (R8).
class PumpCandidate extends Equatable {
  const PumpCandidate({
    required this.litersMl,
    required this.litersDecimals,
    required this.unitPriceMilli,
    required this.totalHalalas,
    this.litersBox,
    this.unitPriceBox,
    this.totalBox,
  });

  /// Milliliters. The stabilizer compares this, not [litersDecimals].
  final int litersMl;

  /// Decimals read on the display (1–3), or the ones chosen when the point
  /// was put back. Used only to show the value the way it was read.
  final int litersDecimals;

  /// SAR per liter in thousandths.
  final int unitPriceMilli;

  /// Amount in halalas.
  final int totalHalalas;

  /// Where each value was read, in the upright crop's pixels (R39). Not part
  /// of equality: the parser and the stabilizer compare values only.
  final IntRect? litersBox;
  final IntRect? unitPriceBox;
  final IntRect? totalBox;

  /// The three values the stabilizer compares.
  (int, int, int) get key => (litersMl, unitPriceMilli, totalHalalas);

  @override
  List<Object?> get props => [
    litersMl,
    litersDecimals,
    unitPriceMilli,
    totalHalalas,
  ];

  @override
  String toString() =>
      'PumpCandidate(ml: $litersMl/$litersDecimals, milli: $unitPriceMilli, '
      'halalas: $totalHalalas)';
}

/// OcrSnapshot → [PumpCandidate]. Pure. It never sees the published price or
/// the tank capacity, so a real mismatch stays visible (FR-042).
class PumpTextParser {
  const PumpTextParser();

  static const int maxTokens = 6;

  static final _priceLabel = RegExp(r'price|unit|/\s*l\b|per\s|ppl|سعر|اللتر');
  static final _litersLabel = RegExp(
    r'lit(?:re|er)s?|\bltrs?\b|\bltr\b|\bvol|الكمية|لتر|كمية',
  );
  static final _totalLabel = RegExp(
    r'sale|amount|total|\bsar\b|المبلغ|اجمالي|الاجمالي|ريال|مبلغ',
  );

  PumpCandidate? parse(OcrSnapshot snapshot) {
    final tokens = _collect(snapshot);
    if (tokens.length < 3) return null;

    // The three tallest numbers are the display; others are noise.
    final byHeight = [...tokens]
      ..sort((a, b) {
        final c = b.height.compareTo(a.height);
        return c != 0 ? c : a.index.compareTo(b.index);
      });
    final top3 = byHeight.take(3).toList()
      ..sort(
        (a, b) =>
            a.y.compareTo(b.y) != 0 ? a.y.compareTo(b.y) : a.x.compareTo(b.x),
      );

    final assignments = <_Assignment>[];

    // 1. Labels name every field.
    final labelled = _fromLabels(tokens);
    if (labelled != null) assignments.add(labelled);

    // 2. Standard stacked layout: total, liters, price from the top.
    assignments.add(
      _Assignment(top3[0], top3[1], top3[2], labelled: false, layout: true),
    );

    // 3. Every permutation of the three tallest numbers.
    for (final p in _permutations(top3)) {
      assignments.add(_Assignment(p[0], p[1], p[2]));
    }

    _Scored? best;
    var ambiguous = false;
    for (final a in assignments) {
      for (final s in _score(a)) {
        if (best == null || s.score > best.score) {
          best = s;
          ambiguous = false;
        } else if (s.score == best.score && s.candidate != best.candidate) {
          // Same score, different values: only the (liters, price, total)
          // triple matters, not the decimals shown.
          if (s.candidate.key != best.candidate.key) ambiguous = true;
        }
      }
    }
    if (best == null || ambiguous) return null;
    if (!best.consistent && !best.labelled) return null;
    return best.candidate;
  }

  // -- Tokens ---------------------------------------------------------------

  List<_Num> _collect(OcrSnapshot snapshot) {
    final lines = snapshot.lines;
    final out = <_Num>[];
    var index = 0;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final text = NumberNormalizer.mergeSpaceGroups(
        NumberNormalizer.normalizeLine(line.text),
      );
      final nums = NumberNormalizer.numbers(text);
      if (nums.isEmpty) continue;
      final lower = text.toLowerCase();
      for (var n = 0; n < nums.length; n++) {
        final t = nums[n];
        final value = t.asDecimal();
        if (value == null) continue;
        final digitCount = t.text.replaceAll(RegExp(r'[.,]'), '').length;
        if (digitCount > 8) continue;
        final prevEnd = n == 0 ? 0 : nums[n - 1].end;
        final own = lower.substring(prevEnd, t.start);
        // Share of the line's width the token spans gives it its own box.
        final box = tokenBox(line, text, t);
        out.add(
          _Num(
            index: index++,
            value: value,
            box: box,
            labelText: own,
            lineIndex: i,
          ),
        );
      }
    }
    // Labels printed beside or above the number, on their own lines.
    for (final n in out) {
      final buf = StringBuffer(n.labelText);
      for (var i = 0; i < lines.length; i++) {
        if (i == n.lineIndex) continue;
        final other = lines[i];
        final otherDigits = NumberNormalizer.numbers(
          NumberNormalizer.normalizeLine(other.text),
        );
        if (otherDigits.isNotEmpty) continue;
        final overlap = _verticalOverlap(other.box, n.box);
        final leftOf = other.box.centerX < n.box.centerX;
        final above =
            other.box.bottom <= n.box.top + n.box.height * 0.3 &&
            (n.box.top - other.box.bottom) < n.box.height * 1.2 &&
            (other.box.centerX - n.box.centerX).abs() < n.box.width * 2;
        if ((overlap >= 0.5 && leftOf) || above) {
          buf.write(' ${other.text.toLowerCase()}');
        }
      }
      n.context = buf.toString();
    }

    // Up to 6 numbers, the tallest first, then back in reading order.
    if (out.length > maxTokens) {
      out.sort((a, b) => b.height.compareTo(a.height));
      out.removeRange(maxTokens, out.length);
      out.sort((a, b) => a.index.compareTo(b.index));
    }
    return out;
  }

  double _verticalOverlap(IntRect a, IntRect b) {
    final top = a.top > b.top ? a.top : b.top;
    final bottom = a.bottom < b.bottom ? a.bottom : b.bottom;
    final overlap = bottom - top;
    final h = b.height <= 0 ? 1 : b.height;
    return overlap <= 0 ? 0 : overlap / h;
  }

  _Assignment? _fromLabels(List<_Num> tokens) {
    _Num? total, liters, price;
    for (final t in tokens) {
      final ctx = t.context;
      final isPrice = _priceLabel.hasMatch(ctx);
      final isLiters = _litersLabel.hasMatch(ctx);
      final isTotal = _totalLabel.hasMatch(ctx);
      if (isPrice) {
        price ??= t;
      } else if (isLiters) {
        liters ??= t;
      } else if (isTotal) {
        total ??= t;
      }
    }
    if (total == null || liters == null || price == null) return null;
    if ({total.index, liters.index, price.index}.length != 3) return null;
    return _Assignment(total, liters, price, labelled: true);
  }

  Iterable<List<_Num>> _permutations(List<_Num> t) sync* {
    for (final a in [0, 1, 2]) {
      for (final b in [0, 1, 2]) {
        if (b == a) continue;
        final c = 3 - a - b;
        yield [t[a], t[b], t[c]];
      }
    }
  }

  // -- Scoring --------------------------------------------------------------

  Iterable<_Scored> _score(_Assignment a) sync* {
    final totals = _totalOptions(a.total.value);
    final liters = _litersOptions(a.liters.value);
    final prices = _priceOptions(a.price.value);
    for (final t in totals) {
      for (final l in liters) {
        for (final p in prices) {
          final consistent = (l.ml * p.milli + 5000) ~/ 10000 == t.halalas;
          var score = 0;
          if (consistent) score += 100;
          if (a.labelled) score += 30;
          if (a.layout) score += 5;
          // Prefer values read as shown over values with a re-inserted point.
          if (!t.reinserted) score += 3;
          if (!l.reinserted) score += 3;
          if (!p.reinserted) score += 3;
          // Reading liters at 2 decimals is the common display.
          if (l.decimals == 2) score += 1;
          yield _Scored(
            PumpCandidate(
              litersMl: l.ml,
              litersDecimals: l.decimals,
              unitPriceMilli: p.milli,
              totalHalalas: t.halalas,
              litersBox: a.liters.box,
              unitPriceBox: a.price.box,
              totalBox: a.total.box,
            ),
            score,
            consistent,
            a.labelled,
          );
        }
      }
    }
  }

  List<_Total> _totalOptions(DecimalValue v) {
    final out = <_Total>[];
    void add(int halalas, bool reinserted) {
      if (halalas >= 1 && halalas <= 300000) {
        out.add(_Total(halalas, reinserted));
      }
    }

    if (v.hadPoint) {
      if (v.decimals <= 2) {
        add(v.units * _pow10(2 - v.decimals), false);
      } else if (v.units % 10 == 0) {
        add(v.units ~/ 10, false); // 3 decimals ending in 0
      }
    } else {
      add(v.units, true); // `8960` → 89.60
      add(v.units * 100, true); // whole riyals
    }
    return out;
  }

  List<_Liters> _litersOptions(DecimalValue v) {
    final out = <_Liters>[];
    void add(int ml, int decimals, bool reinserted) {
      if (ml >= 1 && ml <= 300000) out.add(_Liters(ml, decimals, reinserted));
    }

    if (v.hadPoint) {
      add(v.units * _pow10(3 - v.decimals), v.decimals, false);
    } else {
      add(v.units * 10, 2, true); // `3845` → 38.45
      add(v.units, 3, true); // `4472` → 4.472
    }
    return out;
  }

  List<_Price> _priceOptions(DecimalValue v) {
    final out = <_Price>[];
    void add(int milli, bool reinserted) {
      // FR-043: a whole number of halalas only; 2.335 is a misread.
      if (milli >= 500 && milli <= 9990 && milli % 10 == 0) {
        out.add(_Price(milli, reinserted));
      }
    }

    if (v.hadPoint) {
      add(v.units * _pow10(3 - v.decimals), false);
    } else {
      add(v.units * 10, true); // `233` → 2.33
      add(v.units * 1000, true); // `2` → 2.00
    }
    return out;
  }

  int _pow10(int n) {
    var r = 1;
    for (var i = 0; i < n; i++) {
      r *= 10;
    }
    return r;
  }
}

class _Num {
  _Num({
    required this.index,
    required this.value,
    required this.box,
    required this.labelText,
    required this.lineIndex,
  }) : context = labelText;

  final int index;
  final DecimalValue value;
  final IntRect box;
  final String labelText;
  final int lineIndex;
  String context;

  int get height => box.height;
  double get y => box.centerY;
  double get x => box.centerX;
}

class _Assignment {
  const _Assignment(
    this.total,
    this.liters,
    this.price, {
    this.labelled = false,
    this.layout = false,
  });

  final _Num total;
  final _Num liters;
  final _Num price;
  final bool labelled;
  final bool layout;
}

class _Total {
  const _Total(this.halalas, this.reinserted);
  final int halalas;
  final bool reinserted;
}

class _Liters {
  const _Liters(this.ml, this.decimals, this.reinserted);
  final int ml;
  final int decimals;
  final bool reinserted;
}

class _Price {
  const _Price(this.milli, this.reinserted);
  final int milli;
  final bool reinserted;
}

class _Scored {
  const _Scored(this.candidate, this.score, this.consistent, this.labelled);
  final PumpCandidate candidate;
  final int score;
  final bool consistent;
  final bool labelled;
}
