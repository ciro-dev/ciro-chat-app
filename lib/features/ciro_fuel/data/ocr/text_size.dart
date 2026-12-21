import 'dart:math' as math;

import 'number_normalizer.dart';
import 'ocr_snapshot.dart';

/// Whether the text in a frame is big enough for the recognizer (R51).
///
/// ML Kit wants each character at least 16 px tall; smaller text is misread
/// or missed. On the 2026-12-19 iPhone test the odometer's digits were about
/// 11 px: the step locked on 9,482 instead of 48,215, and the gauge, its
/// letters as small, wasn't read.
class TextSize {
  const TextSize._();

  /// The tallest line holding a digit must be at least this tall, in the
  /// upright crop's pixels (camera pixels: the crop is never scaled).
  static const int minLinePx = 16;

  static final _digit = RegExp(r'\d');

  /// `true` when even the tallest number in the frame is under [minLinePx];
  /// `null` when the frame holds no digit, so there is nothing to judge.
  static bool? tooSmall(OcrSnapshot snapshot) {
    var tallest = -1;
    for (final l in snapshot.lines) {
      if (!_digit.hasMatch(NumberNormalizer.normalizeDigits(l.text))) continue;
      tallest = math.max(tallest, l.box.height);
    }
    if (tallest < 0) return null;
    return tallest < minLinePx;
  }
}

/// The "move closer" hint across frames (R51). It turns on or off only when
/// [framesToSwitch] judged frames in a row agree, so it doesn't flicker.
/// Frames with no digit leave it as it is.
class TextSizeHint {
  static const int framesToSwitch = 2;

  bool _on = false;
  bool? _last;
  int _streak = 0;

  bool get on => _on;

  /// Judges [snapshot] and returns whether the hint is on after it.
  bool add(OcrSnapshot snapshot) {
    final small = TextSize.tooSmall(snapshot);
    if (small == null) return _on;
    if (small == _last) {
      _streak++;
    } else {
      _last = small;
      _streak = 1;
    }
    if (_streak >= framesToSwitch) _on = small;
    return _on;
  }

  void reset() {
    _on = false;
    _last = null;
    _streak = 0;
  }
}
