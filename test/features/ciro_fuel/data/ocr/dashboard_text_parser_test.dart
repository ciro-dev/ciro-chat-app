import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/dashboard_text_parser.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ocr_fixture_loader.dart';

OcrSnapshot snap(List<String> lines) => OcrSnapshot([
  for (var i = 0; i < lines.length; i++)
    OcrLine(lines[i], IntRect(10, 10 + i * 50, 300, 50 + i * 50)),
]);

void main() {
  const parser = DashboardTextParser();

  group('fixtures', () {
    final fixtures = loadOcrFixtures('dashboard');
    test('there are at least 40 dashboard fixtures', () {
      expect(fixtures.length, greaterThanOrEqualTo(40));
    });
    for (final f in fixtures) {
      test(f.name, () {
        final got = parser.parse(f.snapshot);
        if (f.expected == null) {
          expect(got, isNull, reason: f.source);
        } else {
          expect(got, isNotNull, reason: f.source);
          expect(got!.odometerKm, f.expected!['odometerKm']);
          expect(got.dteKm, f.expected!['dteKm']);
        }
      });
    }
  });

  group('odometer', () {
    test('the ODO label wins over a bigger number', () {
      final c = parser.parse(snap(['ODO 5000 km', '12345678'])); // not whole km
      expect(c?.odometerKm, 5000);
    });

    test('without a label the largest km value is used', () {
      expect(parser.parse(snap(['5 km', '80123 km']))?.odometerKm, 80123);
    });

    test('a single number of 4+ digits is accepted', () {
      expect(parser.parse(snap(['REAR', '8123']))?.odometerKm, 8123);
    });

    test('a 1–2 digit odometer is never accepted: keep reading', () {
      // 2026-12-19 iPhone test: ML Kit read only `5 km` of `048215 km`
      // and the step locked on 5.
      expect(parser.parse(snap(['5 km'])), isNull);
      expect(parser.parse(snap(['48 km'])), isNull);
      expect(parser.parse(snap(['ODO 5 km'])), isNull);
      expect(parser.parse(snap(['ODO 0 km'])), isNull);
      expect(parser.parse(snap(['5 km', 'DTE 85 km'])), isNull);
    });

    test('3 digits, or a full padded display of any value, still read', () {
      expect(parser.parse(snap(['ODO 123 km']))?.odometerKm, 123);
      expect(parser.parse(snap(['482 km']))?.odometerKm, 482);
      expect(parser.parse(snap(['000005 km']))?.odometerKm, 5);
      expect(parser.parse(snap(['ODO 000000 km']))?.odometerKm, 0);
    });

    test('a 1–2 digit km number can still be the D.T.E.', () {
      final c = parser.parse(snap(['48215 km', '45 km']));
      expect((c?.odometerKm, c?.dteKm), (48215, 45));
    });

    test('3-digit unlabelled numbers are not an odometer', () {
      expect(parser.parse(snap(['845'])), isNull);
    });

    test('decimals are not odometers', () {
      expect(parser.parse(snap(['345.6 km'])), isNull);
    });

    test('miles give no candidate and are never converted', () {
      expect(parser.parse(snap(['ODO 94512 mi'])), isNull);
      expect(parser.parse(snap(['94,512 miles'])), isNull);
    });
  });

  group('D.T.E.', () {
    for (final label in ['DTE', 'D.T.E', 'RANGE', 'Rng', 'to empty']) {
      test('label $label', () {
        final c = parser.parse(snap(['ODO 152340 km', '$label 80 km']));
        expect(c?.dteKm, 80);
      });
    }

    test('two unlabelled km values: the smaller one is D.T.E.', () {
      final c = parser.parse(snap(['152340 km', '80 km']));
      expect((c?.odometerKm, c?.dteKm), (152340, 80));
    });

    test('D.T.E. above 1,500 is dropped', () {
      final c = parser.parse(snap(['ODO 152340 km', 'DTE 1501 km']));
      expect(c?.dteKm, isNull);
      expect(c?.odometerKm, 152340);
    });

    test('1,500 is accepted', () {
      final c = parser.parse(snap(['ODO 152340 km', 'DTE 1500 km']));
      expect(c?.dteKm, 1500);
    });
  });

  group('ignored tokens', () {
    for (final noise in [
      '12:45',
      '23°C',
      '45 %',
      '120 km/h',
      '3200 rpm',
      'AVG 8 L/100km',
      'TRIP A 345 km',
      'TRIP B 120 km',
      '120 mph',
    ]) {
      test(noise, () {
        final c = parser.parse(snap(['ODO 152340 km', noise]));
        expect((c?.odometerKm, c?.dteKm), (152340, null));
      });
    }
  });

  // 2026-12-18: an LCD showing `0482 15 km` (48,215 km) was read as 5 km,
  // then as 482 km (R50, SC-022).
  group('split odometer digits (R50)', () {
    OcrLine at(String text, int left, int right, {int top = 10}) =>
        OcrLine(text, IntRect(left, top, right, top + 30));

    test('one line, with km', () {
      expect(parser.parse(snap(['0482 15 km']))?.odometerKm, 48215);
    });

    test('one line, km not read', () {
      expect(parser.parse(snap(['0482 15']))?.odometerKm, 48215);
    });

    test('a misread digit right before km (I5km)', () {
      expect(parser.parse(snap(['0482 I5km']))?.odometerKm, 48215);
      expect(parser.parse(snap(['0482 I5 km']))?.odometerKm, 48215);
    });

    test('a symbol between the two parts', () {
      expect(parser.parse(snap(['0482 • 15 km']))?.odometerKm, 48215);
    });

    test('two lines side by side on one row', () {
      final c = parser.parse(
        OcrSnapshot([at('0482', 10, 90), at('15 km', 100, 160)]),
      );
      expect(c?.odometerKm, 48215);
    });

    test('a long number without leading zero joins only before km', () {
      expect(parser.parse(snap(['48215 3 km']))?.odometerKm, 482153);
      expect(parser.parse(snap(['ODO 48215', '15']))?.odometerKm, 48215);
    });

    test('one digit after the padded part (T320)', () {
      expect(parser.parse(snap(['0482 5 km']))?.odometerKm, 4825);
      expect(
        parser
            .parse(OcrSnapshot([at('0482', 10, 90), at('5 km', 100, 150)]))
            ?.odometerKm,
        4825,
      );
      expect(parser.parse(snap(['0482 • 5 km']))?.odometerKm, 4825);
    });

    // 2026-12-19 iPhone test: the thin `1` of `15` can come apart too.
    test('three parts: the padded digits, a lone 1, then 5 km', () {
      expect(parser.parse(snap(['0482 1 5 km']))?.odometerKm, 48215);
      expect(
        parser
            .parse(OcrSnapshot([at('0482 1', 10, 100), at('5 km', 106, 150)]))
            ?.odometerKm,
        48215,
      );
      expect(
        parser
            .parse(
              OcrSnapshot([
                at('0482', 10, 90),
                at('1', 96, 104),
                at('5 km', 110, 150),
              ]),
            )
            ?.odometerKm,
        48215,
      );
    });

    test('joined parts never pass 7 digits', () {
      expect(
        parser.parse(snap(['0482 153 15 km'])),
        isNot(predicate<DashboardCandidate?>((c) => c?.odometerKm == 48215315)),
      );
    });

    test('ODO with a D.T.E. on its own line keeps both (T320)', () {
      final c = parser.parse(snap(['ODO 12345 km', '85 km']));
      expect(c?.odometerKm, 12345);
      expect(c?.dteKm, 85);
    });

    test('TRIP beside a split odometer is still ignored (T320)', () {
      final c = parser.parse(snap(['0482 15 km', 'TRIP 345.6']));
      expect(c?.odometerKm, 48215);
    });

    // 2026-12-19 iPhone log: ML Kit read `048215 km` as `482 15 km` (the
    // padding zero missed) in 39 frames, which gave no reading.
    test('3 digits then 2 before km: a padding zero OCR missed', () {
      expect(parser.parse(snap(['482 15 km']))?.odometerKm, 48215);
      expect(parser.parse(snap(['482 15km']))?.odometerKm, 48215);
      expect(parser.parse(snap(['482 I5 km']))?.odometerKm, 48215);
    });

    test('3 digits then 1, or no km: still no reading', () {
      expect(parser.parse(snap(['482 5 km'])), isNull);
      expect(parser.parse(snap(['482 15'])), isNull);
      expect(parser.parse(snap(['482 15 kn'])), isNull);
    });

    // Same log: `g482 15` (the padding zero read as g, so 9) gave 9482.
    test('a number with a short one right after it is not an odometer', () {
      expect(parser.parse(snap(['g482 15'])), isNull);
      expect(parser.parse(snap(['9482 15'])), isNull);
      expect(parser.parse(snap(['1482 I5 kr'])), isNull);
      expect(parser.parse(snap(['ODO 9482 15'])), isNull);
      expect(parser.parse(snap(['REAR 9482 • 15'])), isNull);
    });

    test('a short number after km, or on its own line, is no part of it', () {
      expect(parser.parse(snap(['ODO 48215 km 15']))?.odometerKm, 48215);
      expect(parser.parse(snap(['ODO 48215', '15']))?.odometerKm, 48215);
      expect(parser.parse(snap(['9482', '15']))?.odometerKm, 9482);
      expect(parser.parse(snap(['ODO 48215 TRIP 15']))?.odometerKm, 48215);
    });

    test('a cut-short padded display is not an odometer', () {
      expect(parser.parse(snap(['0482'])), isNull);
      expect(parser.parse(snap(['ODO 0482 km'])), isNull);
    });

    test('far apart on one row: no join, and no partial lock', () {
      final c = parser.parse(
        OcrSnapshot([at('0482', 10, 90), at('5 km', 400, 450)]),
      );
      expect(c, isNull);
    });

    test('a 1–2 digit km number never beats a long number on its row', () {
      final c = parser.parse(
        OcrSnapshot([at('48215', 10, 110), at('5 km', 400, 450)]),
      );
      expect(c?.odometerKm, 48215);
    });

    test('times, speeds and grouped thousands are not joined', () {
      expect(parser.parse(snap(['0482 12:45'])), isNull);
      expect(parser.parse(snap(['0482 15 km/h'])), isNull);
      expect(parser.parse(snap(['ODO 152 340 km']))?.odometerKm, 152340);
    });

    test('full padded displays still read', () {
      expect(parser.parse(snap(['048215 km']))?.odometerKm, 48215);
      expect(parser.parse(snap(['ODO 000000 km']))?.odometerKm, 0);
      expect(parser.parse(snap(['ODO 000123 km']))?.odometerKm, 123);
    });

    test('a D.T.E. beside a split odometer stays a D.T.E.', () {
      final c = parser.parse(snap(['0482 15 km', 'DTE 85 km']));
      expect((c?.odometerKm, c?.dteKm), (48215, 85));
    });
  });

  test('the odometer range tops out at 1,999,999', () {
    expect(parser.parse(snap(['ODO 1,999,999 km']))?.odometerKm, 1999999);
    expect(parser.parse(snap(['ODO 2,000,000 km'])), isNull);
  });
}
