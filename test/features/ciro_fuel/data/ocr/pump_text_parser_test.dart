import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_snapshot.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/pump_text_parser.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ocr_fixture_loader.dart';

OcrSnapshot snap(List<String> lines, {int height = 60}) => OcrSnapshot([
  for (var i = 0; i < lines.length; i++)
    OcrLine(
      lines[i],
      IntRect(
        20,
        20 + i * (height + 20),
        20 + 18 * lines[i].length,
        20 + i * (height + 20) + height,
      ),
    ),
]);

void main() {
  const parser = PumpTextParser();

  group('fixtures', () {
    final fixtures = loadOcrFixtures('pump');
    test('there are at least 40 pump fixtures', () {
      expect(fixtures.length, greaterThanOrEqualTo(40));
    });
    for (final f in fixtures) {
      test(f.name, () {
        final got = parser.parse(f.snapshot);
        if (f.expected == null) {
          expect(got, isNull, reason: f.source);
        } else {
          expect(got, isNotNull, reason: f.source);
          expect(got!.litersMl, f.expected!['litersMl'], reason: 'liters');
          expect(
            got.litersDecimals,
            f.expected!['litersDecimals'],
            reason: 'liters decimals',
          );
          expect(
            got.unitPriceMilli,
            f.expected!['unitPriceMilli'],
            reason: 'price',
          );
          expect(
            got.totalHalalas,
            f.expected!['totalHalalas'],
            reason: 'total',
          );
        }
      });
    }
  });

  group('labels', () {
    test('assignment from labels, in any row order', () {
      final c = parser.parse(
        snap(['PRICE 2.33', 'SALE SAR 104.20', 'LITRES 44.72']),
      );
      expect(c?.totalHalalas, 10420);
      expect(c?.litersMl, 44720);
      expect(c?.unitPriceMilli, 2330);
    });

    test('a labelled but inconsistent display still parses', () {
      // Pumps round in their own way; labels name every field.
      final c = parser.parse(
        snap(['SALE 104.00', 'LITRES 44.72', 'PRICE 2.33']),
      );
      expect(c, isNotNull);
      expect(c!.totalHalalas, 10400);
    });
  });

  group('decimals', () {
    test('litersDecimals records the precision read: 44.72 → 2', () {
      final c = parser.parse(snap(['104.20', '44.72', '2.33']));
      expect(c?.litersDecimals, 2);
      expect(c?.litersMl, 44720);
    });

    test('30.000 → 3 and keeps the zeros', () {
      final c = parser.parse(snap(['69.90', '30.000', '2.33']));
      expect(c?.litersDecimals, 3);
      expect(c?.litersMl, 30000);
    });

    test('a re-inserted point gives the decimals of the assignment chosen', () {
      final c = parser.parse(snap(['10420', '4472', '233']));
      expect(c?.litersDecimals, 2);
      expect(c?.litersMl, 44720);
      // The same digits at 3 decimals do not satisfy the consistency check.
      final d = parser.parse(snap(['1042', '4472', '233']));
      expect(d?.litersDecimals, 3);
      expect(d?.litersMl, 4472);
      expect(d?.totalHalalas, 1042);
    });

    test('3-decimal liters are accepted, 4 are not', () {
      expect(
        parser.parse(snap(['SALE 104.20', 'LITRES 44.7234', 'PRICE 2.33'])),
        isNull,
      );
    });
  });

  group('consistency', () {
    test('uses floor((ml × milli + 5000) / 10000), the backend formula', () {
      // 61.45 L × 2.33 = 143.1785 → 14318 halalas (not 14317).
      final c = parser.parse(snap(['143.18', '61.45', '2.33']));
      expect(c?.totalHalalas, 14318);
      // 14317 is one halala off: unlabelled and inconsistent → null.
      expect(parser.parse(snap(['143.17', '61.45', '2.33'])), isNull);
    });

    test('inconsistent and unlabelled is null', () {
      expect(parser.parse(snap(['104.20', '44.72', '2.34'])), isNull);
    });
  });

  group('FR-043', () {
    test('2.335 is never a candidate', () {
      expect(
        parser.parse(snap(['SALE 104.31', 'LITRES 44.72', 'PRICE 2.335'])),
        isNull,
      );
    });

    test('2.330 counts as 233 halalas', () {
      final c = parser.parse(snap(['104.20', '44.72', '2.330']));
      expect(c?.unitPriceMilli, 2330);
    });
  });

  group('plausibility', () {
    test('price above 9.99 is not a candidate', () {
      expect(
        parser.parse(snap(['SALE 104.20', 'LITRES 4.20', 'PRICE 24.80'])),
        isNull,
      );
    });

    test('liters above 300 are not a candidate', () {
      expect(
        parser.parse(snap(['SALE 1000.00', 'LITRES 450.00', 'PRICE 2.33'])),
        isNull,
      );
    });

    test('limits: 0.50 SAR/L and 9.99 SAR/L are fine', () {
      final low = parser.parse(
        snap(['SALE 10.00', 'LITRES 20.00', 'PRICE 0.50']),
      );
      expect(low?.unitPriceMilli, 500);
      final high = parser.parse(
        snap(['SALE 99.90', 'LITRES 10.00', 'PRICE 9.99']),
      );
      expect(high?.unitPriceMilli, 9990);
    });
  });

  test('the parser takes no published price and no tank capacity', () {
    // A price far from any published one still parses: FR-042 warns later.
    final c = parser.parse(snap(['SALE 87.20', 'LITRES 40.00', 'PRICE 2.18']));
    expect(c?.unitPriceMilli, 2180);
  });

  test('stacked layout is total, liters, price', () {
    final c = parser.parse(snap(['104.20', '44.72', '2.33']));
    expect(
      (c?.totalHalalas, c?.litersMl, c?.unitPriceMilli),
      (10420, 44720, 2330),
    );
  });
}
