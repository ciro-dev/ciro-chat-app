import 'number_normalizer.dart';
import 'ocr_snapshot.dart';

/// The box of number [t] in [line], whose normalized text is [text]: the
/// element that holds it, else its share of the line's width.
IntRect tokenBox(OcrLine line, String text, NumberToken t) {
  for (final e in line.elements) {
    final et = NumberNormalizer.normalizeLine(e.text);
    if (et.contains(t.text)) return e.box;
  }
  if (text.isEmpty) return line.box;
  final w = line.box.width;
  final l = line.box.left + (w * t.start / text.length).round();
  final r = line.box.left + (w * t.end / text.length).round();
  return IntRect(l, line.box.top, r <= l ? l + 1 : r, line.box.bottom);
}
