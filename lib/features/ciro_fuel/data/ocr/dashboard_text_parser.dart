import 'dart:math' as math;

import 'package:equatable/equatable.dart';

import 'gauge_reader.dart';
import 'number_normalizer.dart';
import 'ocr_snapshot.dart';
import 'token_box.dart';

/// What the dashboard parser found in one frame.
class DashboardCandidate extends Equatable {
  const DashboardCandidate({
    required this.odometerKm,
    this.dteKm,
    this.gauge,
    this.odometerBox,
    this.dteBox,
  });

  final int odometerKm;

  /// Distance to empty, when the dashboard shows one.
  final int? dteKm;

  /// The fuel gauge, read from the same frame's pixels (step 1 only, R48).
  final GaugeCandidate? gauge;

  /// Where each value was read, in the upright crop's pixels (R39). Not part
  /// of equality: the stabilizer compares values only.
  final IntRect? odometerBox;
  final IntRect? dteBox;

  DashboardCandidate withGauge(GaugeCandidate? g) => DashboardCandidate(
    odometerKm: odometerKm,
    dteKm: dteKm,
    gauge: g,
    odometerBox: odometerBox,
    dteBox: dteBox,
  );

  @override
  List<Object?> get props => [odometerKm, dteKm, gauge];

  @override
  String toString() =>
      'DashboardCandidate(odo: $odometerKm, dte: $dteKm, gauge: $gauge)';
}

/// OcrSnapshot → [DashboardCandidate] (R8). Pure; never converts units: miles
/// give no candidate.
class DashboardTextParser {
  const DashboardTextParser();

  static const int maxOdometerKm = 1999999;

  /// Digits an odometer needs as read, leading zeros included: `000005`
  /// counts 6. A 1–2 digit reading is most likely the end of a longer
  /// display that OCR missed (`5 km` of `048215 km` on the 2026-12-19 iPhone
  /// test), so the camera keeps reading instead (R50). A new car showing
  /// fewer than 100 km on an unpadded display goes to the skip request
  /// after 3 tries (FR-026).
  static const int minOdometerDigits = 3;
  static const int maxDteKm = 1500;

  static final _odoLabel = RegExp(r'odo|odometer|عداد|المسافة\s*الكلية');
  static final _dteLabel = RegExp(
    r'd\.?\s?t\.?\s?e\b|dte|range|rng|to\s*empty|المدى|المتبقي',
  );
  static final _ignoreBefore = RegExp(
    r'trip|avg|average|l\s*/\s*100|mpg|rpm|rng\s*avg|رحلة|متوسط',
  );
  static final _ignoreAfter = RegExp(
    r'^\s*(km\s*/\s*h|kph|mph|rpm|%|°|℃|℉|l\s*/\s*100|mpg|am\b|pm\b|min\b|h\b)',
  );
  static final _kmAfter = RegExp(r'^\s*(km|kms|كم)(?![a-z/])');
  static final _miAfter = RegExp(r'^\s*(mi|miles)\b');

  /// A short word right before `km` holding a digit and letters OCR mixes up
  /// with digits: `I5km`, `I5 km` (R50).
  static final _shortBeforeKm = RegExp(
    r'(?<=^|\s)([0-9OoDQIl|i!ZzSs$Bgq]{1,3})(?=\s*(?:[kK][mM][sS]?|كم)(?![a-zA-Z/]))',
  );

  /// What may sit between two parts of one split number: spaces and at most
  /// one symbol, never a letter, a separator or a unit mark (R50).
  static final _joinGap = RegExp(r'^\s*[^\w\s.,:/%°\-؀-ۿ]?\s*$');
  static final _digitsOnly = RegExp(r'^\d+$');

  /// Between a number and a short one right after it: spaces and at most
  /// one other glyph, a letter OCR mixed up with a digit included (`1482 I5`).
  static final _tailGap = RegExp(r'^\s*\S?\s*$');

  DashboardCandidate? parse(OcrSnapshot snapshot) {
    final tokens = _tokens(snapshot);
    if (tokens.isEmpty) return null;

    final anyMiles = tokens.any((t) => t.miles);
    final km = tokens.where((t) => t.km).toList();
    if (anyMiles && km.isEmpty) return null;

    final usable = tokens.where((t) => !t.miles).toList();

    // A padded display cut short (`0482` of `048215`) and a 1–2 digit
    // number are never an odometer: both are part of a longer number, not
    // the reading (R50). A short km number can still be the D.T.E.
    bool canBeOdometer(_Token t) =>
        t.value <= maxOdometerKm &&
        !t.cutShort &&
        !t.shortTail &&
        t.digits >= minOdometerDigits;

    // Odometer: ODO label, then the largest km value, then the only number
    // of 4 or more digits.
    _Token? odo;
    final labelled =
        usable.where((t) => t.odoLabel && canBeOdometer(t)).toList()
          ..sort((a, b) => b.value.compareTo(a.value));
    if (labelled.isNotEmpty) {
      odo = labelled.first;
    } else {
      final kmTokens =
          usable.where((t) => t.km && !t.dteLabel && canBeOdometer(t)).toList()
            ..sort((a, b) => b.value.compareTo(a.value));
      if (kmTokens.isNotEmpty) {
        odo = kmTokens.first;
      } else {
        final big = usable
            .where((t) => t.digits >= 4 && !t.dteLabel && canBeOdometer(t))
            .toList();
        if (big.length == 1) odo = big.first;
      }
    }
    if (odo == null) return null;

    // D.T.E.: a label, or exactly two km numbers with no label at all.
    _Token? dte;
    final dteLabelled = usable
        .where((t) => t.dteLabel && !identical(t, odo) && t.value <= maxDteKm)
        .toList();
    if (dteLabelled.isNotEmpty) {
      dte = dteLabelled.first;
    } else {
      final kmWhole = usable.where((t) => t.km).toList();
      if (kmWhole.length == 2 && kmWhole.any((t) => identical(t, odo))) {
        final other = kmWhole.firstWhere((t) => !identical(t, odo));
        if (other.value <= maxDteKm && other.value <= odo.value) {
          dte = other;
        }
      }
    }
    return DashboardCandidate(
      odometerKm: odo.value,
      dteKm: dte?.value,
      odometerBox: odo.box,
      dteBox: dte?.box,
    );
  }

  /// The line's text as the parser reads it: digits and confusions fixed,
  /// a short misread number before `km` fixed, space-grouped thousands
  /// merged.
  static String _normalized(String line) => NumberNormalizer.mergeSpaceGroups(
    NumberNormalizer.normalizeLine(line).replaceAllMapped(
      _shortBeforeKm,
      (m) => RegExp(r'\d').hasMatch(m[1]!)
          ? NumberNormalizer.mapConfusions(m[1]!)
          : m[1]!,
    ),
  );

  /// ML Kit can return one display's digits as two lines side by side
  /// (`0482` and `15 km`). A line that ends in a digit and the line right
  /// after it on the same row, starting with a digit, are read as one (R50).
  static List<OcrLine> _mergeRows(List<OcrLine> lines) {
    final rest = lines.toList()
      ..sort((a, b) => a.box.left.compareTo(b.box.left));
    final out = <OcrLine>[];
    while (rest.isNotEmpty) {
      var cur = rest.removeAt(0);
      for (var j = 0; j < rest.length; j++) {
        if (!_continues(cur, rest[j])) continue;
        final next = rest.removeAt(j);
        cur = OcrLine(
          '${cur.text} ${next.text}',
          IntRect(
            math.min(cur.box.left, next.box.left),
            math.min(cur.box.top, next.box.top),
            math.max(cur.box.right, next.box.right),
            math.max(cur.box.bottom, next.box.bottom),
          ),
          [...cur.elements, ...next.elements],
        );
        j = -1; // look again for a third part
      }
      out.add(cur);
    }
    return out;
  }

  static bool _continues(OcrLine a, OcrLine b) {
    final h = math.max(a.box.height, b.box.height);
    final gap = b.box.left - a.box.right;
    if (gap < -h ~/ 4 || gap > h * 1.5) return false;
    final overlap =
        math.min(a.box.bottom, b.box.bottom) - math.max(a.box.top, b.box.top);
    if (overlap < math.min(a.box.height, b.box.height) / 2) return false;
    return RegExp(r'\d\s*$').hasMatch(_normalized(a.text)) &&
        RegExp(r'^\s*\d').hasMatch(_normalized(b.text));
  }

  /// `0482 15` → `048215`: one display's digits that OCR returned as two
  /// numbers (R50), or three (`0482 1 5 km`, a thin `1` apart). Joined only
  /// when the first part is a padded display (leading zero), or has 3 or
  /// more digits and the next ends in `km`, and never past 7 digits. Three
  /// digits: `482 15 km`, `048215` with its padding zero missed, as ML Kit
  /// read it in 39 frames on the 2026-12-19 iPhone log.
  List<NumberToken> _joinSplit(List<NumberToken> nums, String lower) {
    final out = <NumberToken>[];
    for (var i = 0; i < nums.length; i++) {
      var a = nums[i];
      while (i + 1 < nums.length && _joinable(a, nums[i + 1], lower)) {
        final b = nums[i + 1];
        a = NumberToken('${a.text}${b.text}', a.start, b.end);
        i++;
      }
      out.add(a);
    }
    return out;
  }

  bool _joinable(NumberToken a, NumberToken b, String lower) {
    if (!_digitsOnly.hasMatch(a.text) || !_digitsOnly.hasMatch(b.text)) {
      return false;
    }
    final total = a.text.length + b.text.length;
    if (b.text.length > 3 || total < 5 || total > 7) return false;
    if (!_joinGap.hasMatch(lower.substring(a.end, b.start))) return false;
    if (a.start > 0 && lower[a.start - 1] == ':') return false;
    final after = lower.substring(b.end);
    if (after.startsWith(':') || _ignoreAfter.hasMatch(after)) return false;
    final padded = a.text.startsWith('0') && a.text.length >= 3;
    return padded || (a.text.length >= 3 && _kmAfter.hasMatch(after));
  }

  List<_Token> _tokens(OcrSnapshot snapshot) {
    final lines = _mergeRows(snapshot.lines)
      ..sort((a, b) => a.box.top.compareTo(b.box.top));
    final out = <_Token>[];
    for (var i = 0; i < lines.length; i++) {
      final text = _normalized(lines[i].text);
      final lower = text.toLowerCase();
      final nums = _joinSplit(NumberNormalizer.numbers(text), lower);
      for (var n = 0; n < nums.length; n++) {
        final t = nums[n];
        final prevEnd = n == 0 ? 0 : nums[n - 1].end;
        var before = lower.substring(prevEnd, t.start);
        final after = lower.substring(
          t.end,
          n + 1 < nums.length ? nums[n + 1].start : lower.length,
        );
        // Stacked layout: the label sits on the line above the number.
        if (!RegExp(r'[a-z؀-ۿ]').hasMatch(before) && i > 0) {
          final above = lines[i - 1];
          final aboveText = above.text.toLowerCase();
          if (!RegExp(
                r'\d',
              ).hasMatch(NumberNormalizer.normalizeDigits(aboveText)) &&
              (above.box.bottom - lines[i].box.top).abs() <
                  lines[i].box.height * 1.5) {
            before = '$aboveText $before';
          }
        }
        // `g482 15` (`048215`, the zero read as g): a number with a short one
        // right after it that wasn't joined is part of a longer number OCR
        // split, not a reading (R50, the 2026-12-19 iPhone log's 9482).
        final next = n + 1 < nums.length ? nums[n + 1] : null;
        final shortTail =
            next != null &&
            _digitsOnly.hasMatch(next.text) &&
            next.text.length <= 3 &&
            _tailGap.hasMatch(lower.substring(t.end, next.start));
        final token = _classify(
          t,
          text,
          lower,
          before,
          after,
          tokenBox(lines[i], text, t),
          shortTail: shortTail,
        );
        if (token != null) out.add(token);
      }
    }
    return out;
  }

  _Token? _classify(
    NumberToken t,
    String text,
    String lower,
    String before,
    String after,
    IntRect box, {
    bool shortTail = false,
  }) {
    // Whole numbers only: `345.6` (trip) and `2.33` are not odometers.
    final whole = _wholeValue(t.text);
    if (whole == null) return null;

    // Time (12:45) and other punctuation-bound values.
    final prevChar = t.start > 0 ? text[t.start - 1] : '';
    final nextChar = t.end < text.length ? text[t.end] : '';
    bool digitAt(int i) =>
        i >= 0 && i < text.length && RegExp(r'\d').hasMatch(text[i]);
    if ((prevChar == ':' && digitAt(t.start - 2)) ||
        (nextChar == ':' && digitAt(t.end + 1))) {
      return null; // 12:45
    }
    if (_ignoreAfter.hasMatch(after)) return null;
    // `L/100`: the 100 follows a slash.
    if (before.trimRight().endsWith('/')) return null;
    if (_ignoreBefore.hasMatch(before)) return null;

    final km = _kmAfter.hasMatch(after);
    final miles = _miAfter.hasMatch(after) && !km;
    final digits = t.text.replaceAll(RegExp(r'[.,]'), '').length;
    return _Token(
      value: whole,
      digits: digits,
      km: km,
      miles: miles,
      odoLabel: _odoLabel.hasMatch(before),
      dteLabel: _dteLabel.hasMatch(before),
      // `0482`: a leading zero pads a display to its full width (5 or more
      // digits), so fewer digits mean part of it was missed (R50).
      cutShort: t.text.startsWith('0') && digits >= 2 && digits < 5,
      shortTail: shortTail,
      box: box,
    );
  }

  /// `152,340` and `152.340` (one separator, exactly 3 digits after it) are
  /// grouped thousands; one separator followed by 1–2 digits is a decimal and
  /// not a whole number.
  int? _wholeValue(String text) {
    final seps = RegExp(r'[.,]').allMatches(text).toList();
    if (seps.isEmpty) return int.tryParse(text);
    final groups = text.split(RegExp(r'[.,]'));
    final grouped =
        groups.first.isNotEmpty &&
        groups.first.length <= 3 &&
        groups.skip(1).every((g) => g.length == 3);
    if (!grouped) return null;
    return int.tryParse(groups.join());
  }
}

class _Token {
  const _Token({
    required this.value,
    required this.digits,
    required this.km,
    required this.miles,
    required this.odoLabel,
    required this.dteLabel,
    required this.cutShort,
    required this.shortTail,
    required this.box,
  });

  final int value;
  final int digits;
  final bool km;
  final bool miles;
  final bool odoLabel;
  final bool dteLabel;
  final bool cutShort;

  /// A short number follows right after it, not joined (`g482 15`).
  final bool shortTail;
  final IntRect box;
}
