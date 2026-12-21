/// A number found in a line of recognised text.
class NumberToken {
  const NumberToken(this.text, this.start, this.end);

  /// The digits with their inner separators, e.g. `152,340` or `38.45`.
  final String text;

  /// Offsets in the (normalised) line the token was found in.
  final int start;
  final int end;

  /// Integer-only reading: every separator is dropped.
  int? asInteger() {
    final digits = text.replaceAll(RegExp(r'[.,]'), '');
    if (digits.isEmpty || digits.length > 12) return null;
    return int.tryParse(digits);
  }

  /// Decimal reading under the R8 separator rules, or `null` when the token
  /// is not a number.
  DecimalValue? asDecimal() => NumberNormalizer.parseDecimal(text);

  @override
  String toString() => 'NumberToken($text @$start-$end)';
}

/// A decimal read as an integer count of 10^-[decimals] units, so no floating
/// point is involved (`38.45` → units 3845, decimals 2).
class DecimalValue {
  const DecimalValue(this.units, this.decimals, {required this.hadPoint});

  final int units;
  final int decimals;

  /// True when the text had a decimal point (an integer token has none).
  final bool hadPoint;

  @override
  bool operator ==(Object other) =>
      other is DecimalValue &&
      other.units == units &&
      other.decimals == decimals &&
      other.hadPoint == hadPoint;

  @override
  int get hashCode => Object.hash(units, decimals, hadPoint);

  @override
  String toString() => 'DecimalValue($units e-$decimals, point: $hadPoint)';
}

/// Digit and separator clean-up for OCR text (R8). Pure.
class NumberNormalizer {
  const NumberNormalizer._();

  static const _confusions = <String, String>{
    'O': '0',
    'o': '0',
    'D': '0',
    'Q': '0',
    'I': '1',
    'l': '1',
    '|': '1',
    'i': '1',
    '!': '1',
    'Z': '2',
    'z': '2',
    'S': '5',
    's': '5',
    r'$': '5',
    'B': '8',
    'g': '9',
    'q': '9',
  };

  static final _unitSuffix = RegExp(
    r'(km|kms|mi|miles|l|ltr|ltrs|litre|litres|liter|liters|sar|كم|لتر|ريال)$',
    caseSensitive: false,
  );

  /// Arabic-Indic and Eastern Arabic-Indic digits become 0–9, `٫` becomes `.`
  /// and `٬` is removed.
  static String normalizeDigits(String input) {
    final out = StringBuffer();
    for (final unit in input.runes) {
      if (unit >= 0x0660 && unit <= 0x0669) {
        out.writeCharCode(0x30 + unit - 0x0660);
      } else if (unit >= 0x06F0 && unit <= 0x06F9) {
        out.writeCharCode(0x30 + unit - 0x06F0);
      } else if (unit == 0x066B) {
        out.write('.');
      } else if (unit == 0x066C) {
        // thousands separator: dropped
      } else {
        out.writeCharCode(unit);
      }
    }
    return out.toString();
  }

  /// Fixes letter-for-digit confusions, but only inside whitespace-separated
  /// words that are at least 60 % digits or separators once a unit suffix is
  /// removed. `ODO`, `TRIP` and `DTE` are therefore never changed.
  static String fixConfusions(String input) {
    return input.splitMapJoin(
      RegExp(r'\S+'),
      onMatch: (m) => _fixWord(m[0]!),
      onNonMatch: (s) => s,
    );
  }

  static String _fixWord(String word) {
    final unit = _unitSuffix.firstMatch(word);
    var body = word;
    var suffix = '';
    // A trailing "l" or "i" can be a digit or a unit; try the unit reading
    // first, and keep it only when the rest is mostly digits.
    if (unit != null && unit.start > 0) {
      body = word.substring(0, unit.start);
      suffix = word.substring(unit.start);
    }
    if (!_mostlyNumeric(body)) {
      if (suffix.isEmpty) return word;
      // The unit reading failed; try the whole word as digits.
      if (!_mostlyNumeric(word)) return word;
      return _mapConfusions(word);
    }
    return _mapConfusions(body) + suffix;
  }

  static bool _mostlyNumeric(String s) {
    if (s.isEmpty) return false;
    var hits = 0;
    var digits = 0;
    for (final c in s.split('')) {
      if (RegExp(r'[0-9]').hasMatch(c)) {
        hits++;
        digits++;
      } else if (c == '.' || c == ',') {
        hits++;
      }
    }
    return digits >= 1 && hits / s.length >= 0.6;
  }

  static String _mapConfusions(String s) =>
      s.split('').map((c) => _confusions[c] ?? c).join();

  /// Maps every letter-for-digit confusion in [s], with no 60 % rule. For
  /// callers that already know [s] is a number (R50).
  static String mapConfusions(String s) => _mapConfusions(s);

  /// Digits first, then confusions: the form the parsers work on.
  static String normalizeLine(String line) =>
      fixConfusions(normalizeDigits(line));

  static final _spaceGroups = RegExp(
    r'(?<![\d.,])(\d{1,3})((?: \d{3})+)(?![\d])',
  );
  static final _numberPattern = RegExp(r'\d[\d.,]*\d|\d');

  /// Numbers in an already normalised [line], in order. Space-grouped
  /// thousands (`152 340`) are merged first.
  static List<NumberToken> numbers(String line) {
    final merged = line.replaceAllMapped(
      _spaceGroups,
      (m) => '${m[1]}${m[2]!.replaceAll(' ', '')}',
    );
    return [
      for (final m in _numberPattern.allMatches(merged))
        NumberToken(m[0]!, m.start, m.end),
    ];
  }

  /// The merged text [numbers] offsets refer to.
  static String mergeSpaceGroups(String line) => line.replaceAllMapped(
    _spaceGroups,
    (m) => '${m[1]}${m[2]!.replaceAll(' ', '')}',
  );

  /// Decimal reading of [text] (digits and `.` `,` only), per R8:
  ///
  /// * one separator followed by 1–3 digits is a decimal point;
  /// * several equal separators, each followed by exactly 3 digits, are
  ///   grouping (an integer);
  /// * with mixed separators the last one is the decimal point when 1–3
  ///   digits follow it and the earlier ones group by 3.
  ///
  /// Anything else is not a number.
  static DecimalValue? parseDecimal(String text) {
    if (!RegExp(r'^\d[\d.,]*\d$|^\d$').hasMatch(text)) return null;
    final seps = RegExp(r'[.,]').allMatches(text).toList();
    if (seps.isEmpty) {
      return _build(text, 0, hadPoint: false);
    }
    final lastSep = seps.last.start;
    final tail = text.substring(lastSep + 1);
    final head = text.substring(0, lastSep);
    final distinct = seps.map((m) => text[m.start]).toSet();

    if (seps.length == 1) {
      if (tail.isEmpty || tail.length > 3) return null;
      return _build(head + tail, tail.length, hadPoint: true);
    }
    if (distinct.length == 1) {
      // 1,234,567 → grouping. Every group after the first must be 3 digits.
      final groups = text.split(RegExp(r'[.,]'));
      final ok =
          groups.skip(1).every((g) => g.length == 3) &&
          groups.first.isNotEmpty &&
          groups.first.length <= 3;
      if (!ok) return null;
      return _build(groups.join(), 0, hadPoint: false);
    }
    // Mixed separators: the last one is the decimal point.
    if (tail.isEmpty || tail.length > 3) return null;
    final groups = head.split(RegExp(r'[.,]'));
    final ok =
        groups.skip(1).every((g) => g.length == 3) &&
        groups.first.isNotEmpty &&
        groups.first.length <= 3;
    if (!ok) return null;
    return _build(groups.join() + tail, tail.length, hadPoint: true);
  }

  static DecimalValue? _build(
    String digits,
    int decimals, {
    required bool hadPoint,
  }) {
    if (digits.length > 15) return null;
    final units = int.tryParse(digits);
    if (units == null) return null;
    return DecimalValue(units, decimals, hadPoint: hadPoint);
  }
}
