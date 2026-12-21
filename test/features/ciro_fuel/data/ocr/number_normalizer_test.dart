import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/number_normalizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('digits', () {
    test('Arabic-Indic and Eastern Arabic-Indic digits become 0-9', () {
      expect(NumberNormalizer.normalizeDigits('١٥٢٣٤٠ كم'), '152340 كم');
      expect(NumberNormalizer.normalizeDigits('۰۱۲۳۴۵۶۷۸۹'), '0123456789');
      expect(NumberNormalizer.normalizeDigits('٠١٢٣٤٥٦٧٨٩'), '0123456789');
    });

    test('٫ becomes . and ٬ is removed', () {
      expect(NumberNormalizer.normalizeDigits('٤٤٫٧٢'), '44.72');
      expect(NumberNormalizer.normalizeDigits('١٥٢٬٣٤٠'), '152340');
    });

    test('plain text is untouched', () {
      expect(NumberNormalizer.normalizeDigits('ODO 12 km'), 'ODO 12 km');
    });
  });

  group('confusions', () {
    test('are fixed in tokens that are mostly digits', () {
      expect(NumberNormalizer.fixConfusions('1O4.2O'), '104.20');
      expect(NumberNormalizer.fixConfusions('l52S40'), '152540');
      expect(NumberNormalizer.fixConfusions('4B72'), '4872');
      expect(NumberNormalizer.fixConfusions('2.33Z'), '2.332');
      expect(NumberNormalizer.fixConfusions('9g5'), '995');
      expect(NumberNormalizer.fixConfusions(r'$0.40'), '50.40');
      expect(NumberNormalizer.fixConfusions('1|2'), '112');
    });

    test('never touch labels', () {
      for (final w in [
        'ODO',
        'TRIP',
        'DTE',
        'SALE',
        'LITRES',
        'PRICE',
        'Rng',
      ]) {
        expect(NumberNormalizer.fixConfusions(w), w);
      }
      expect(
        NumberNormalizer.fixConfusions('ODO 152340 km TRIP A 345.6'),
        'ODO 152340 km TRIP A 345.6',
      );
    });

    test('a unit suffix is kept and not counted', () {
      expect(NumberNormalizer.fixConfusions('15234Okm'), '152340km');
      expect(NumberNormalizer.fixConfusions('44.72L'), '44.72L');
      expect(NumberNormalizer.fixConfusions('4472l'), '4472l');
    });

    test('a word below 60 % digits is left alone', () {
      expect(NumberNormalizer.fixConfusions('S5'), 'S5');
      expect(NumberNormalizer.fixConfusions('B7C'), 'B7C');
    });

    test('normalizeLine does digits then confusions', () {
      expect(NumberNormalizer.normalizeLine('ODO ١٥٢٣٤O km'), 'ODO 152340 km');
    });
  });

  group('numbers and separators', () {
    List<String> texts(String line) =>
        NumberNormalizer.numbers(line).map((t) => t.text).toList();

    test('finds numbers with inner separators', () {
      expect(texts('ODO 152,340 km TRIP 345.6'), ['152,340', '345.6']);
      expect(texts('12:45 23°C'), ['12', '45', '23']);
    });

    test('space grouping is merged', () {
      expect(texts('ODO 152 340 km'), ['152340']);
      expect(texts('1 234 567'), ['1234567']);
    });

    test('offsets point into the merged line', () {
      final line = NumberNormalizer.mergeSpaceGroups('ODO 152 340 km');
      final t = NumberNormalizer.numbers('ODO 152 340 km').single;
      expect(line.substring(t.start, t.end), '152340');
    });

    test('grouping is an integer', () {
      expect(
        NumberNormalizer.parseDecimal('1,234,567'),
        const DecimalValue(1234567, 0, hadPoint: false),
      );
      expect(
        NumberNormalizer.parseDecimal('1.234.567'),
        const DecimalValue(1234567, 0, hadPoint: false),
      );
    });

    test('one separator followed by 1-3 digits is a decimal', () {
      expect(
        NumberNormalizer.parseDecimal('45,21'),
        const DecimalValue(4521, 2, hadPoint: true),
      );
      expect(
        NumberNormalizer.parseDecimal('45.21'),
        const DecimalValue(4521, 2, hadPoint: true),
      );
      expect(
        NumberNormalizer.parseDecimal('45.210'),
        const DecimalValue(45210, 3, hadPoint: true),
      );
      expect(
        NumberNormalizer.parseDecimal('30.000'),
        const DecimalValue(30000, 3, hadPoint: true),
      );
      expect(
        NumberNormalizer.parseDecimal('2.5'),
        const DecimalValue(25, 1, hadPoint: true),
      );
    });

    test('mixed separators: the last one is the decimal point', () {
      expect(
        NumberNormalizer.parseDecimal('1,234.56'),
        const DecimalValue(123456, 2, hadPoint: true),
      );
      expect(
        NumberNormalizer.parseDecimal('1.234,56'),
        const DecimalValue(123456, 2, hadPoint: true),
      );
      expect(
        NumberNormalizer.parseDecimal('12,345.5'),
        const DecimalValue(123455, 1, hadPoint: true),
      );
    });

    test('anything else is not a number', () {
      expect(NumberNormalizer.parseDecimal('12.3456'), isNull);
      expect(NumberNormalizer.parseDecimal('1,23,456'), isNull);
      expect(NumberNormalizer.parseDecimal('1234,567,89'), isNull);
      expect(NumberNormalizer.parseDecimal('1,2345.6'), isNull);
      expect(NumberNormalizer.parseDecimal('.5'), isNull);
      expect(NumberNormalizer.parseDecimal('5.'), isNull);
      expect(NumberNormalizer.parseDecimal(''), isNull);
    });

    test('a plain integer has no point', () {
      expect(
        NumberNormalizer.parseDecimal('10420'),
        const DecimalValue(10420, 0, hadPoint: false),
      );
    });

    test('integer-only mode strips separators', () {
      expect(NumberNormalizer.numbers('152,340').single.asInteger(), 152340);
      expect(NumberNormalizer.numbers('152.340').single.asInteger(), 152340);
      expect(NumberNormalizer.numbers('94512').single.asInteger(), 94512);
    });
  });
}
