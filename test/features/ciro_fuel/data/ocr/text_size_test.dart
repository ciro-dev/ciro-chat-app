import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_snapshot.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/text_size.dart';
import 'package:flutter_test/flutter_test.dart';

/// A line [height] px tall.
OcrLine line(String text, int height, [int top = 10]) =>
    OcrLine(text, IntRect(10, top, 200, top + height));

OcrSnapshot snap(List<OcrLine> lines) => OcrSnapshot(lines);

void main() {
  group('TextSize.tooSmall', () {
    test('no text, or no digits: nothing to judge', () {
      expect(TextSize.tooSmall(OcrSnapshot.empty), isNull);
      expect(TextSize.tooSmall(snap([line('ODO', 8), line('E', 9)])), isNull);
    });

    // 2026-12-19 iPhone test: the odometer's digits were about 11 px tall
    // and the step locked on 9,482 instead of 48,215.
    test('the tallest number under 16 px is too small', () {
      expect(TextSize.tooSmall(snap([line('0482 15', 11)])), isTrue);
      expect(
        TextSize.tooSmall(snap([line('100', 10), line('15', 15)])),
        isTrue,
      );
    });

    test('a number 16 px or taller is big enough', () {
      expect(TextSize.tooSmall(snap([line('048215 km', 16)])), isFalse);
      expect(
        TextSize.tooSmall(snap([line('120', 9), line('048215', 24, 40)])),
        isFalse,
      );
    });

    test('a tall line with no digit does not count', () {
      expect(
        TextSize.tooSmall(snap([line('TRIP A', 30), line('0482', 11, 50)])),
        isTrue,
      );
    });

    test('Arabic-Indic digits count as digits', () {
      expect(TextSize.tooSmall(snap([line('٠٤٨٢', 11)])), isTrue);
    });
  });

  group('TextSizeHint', () {
    final small = snap([line('0482 15', 11)]);
    final big = snap([line('048215 km', 24)]);
    final none = snap([line('ODO', 8)]);

    test('starts off, and turns on after 2 small frames in a row', () {
      final h = TextSizeHint();
      expect(h.on, isFalse);
      expect(h.add(small), isFalse);
      expect(h.add(small), isTrue);
      expect(h.add(small), isTrue);
    });

    test('turns off after 2 big frames in a row', () {
      final h = TextSizeHint()
        ..add(small)
        ..add(small);
      expect(h.add(big), isTrue);
      expect(h.add(big), isFalse);
    });

    test('one odd frame does not flip it', () {
      final h = TextSizeHint()
        ..add(small)
        ..add(small);
      expect(h.add(big), isTrue);
      expect(h.add(small), isTrue);
      expect(h.add(big), isTrue);
    });

    test('frames with no digits leave it as it is', () {
      final h = TextSizeHint()
        ..add(small)
        ..add(small);
      expect(h.add(none), isTrue);
      expect(h.add(OcrSnapshot.empty), isTrue);
      final off = TextSizeHint()..add(small);
      expect(off.add(none), isFalse);
      // The streak goes on across them.
      expect(off.add(small), isTrue);
    });

    test('reset turns it off', () {
      final h = TextSizeHint()
        ..add(small)
        ..add(small)
        ..reset();
      expect(h.on, isFalse);
      expect(h.add(small), isFalse);
    });
  });
}
