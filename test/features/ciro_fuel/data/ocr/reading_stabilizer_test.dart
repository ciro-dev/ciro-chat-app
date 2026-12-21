import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/dashboard_text_parser.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/gauge_reader.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_snapshot.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/pump_text_parser.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/reading_stabilizer.dart';
import 'package:flutter_test/flutter_test.dart';

DashboardCandidate d(int odo, [int? dte]) =>
    DashboardCandidate(odometerKm: odo, dteKm: dte);

/// With a fuel gauge at [eighths] (null: not read).
DashboardCandidate dg(int odo, int? dte, int? eighths) => DashboardCandidate(
  odometerKm: odo,
  dteKm: dte,
  gauge: eighths == null
      ? null
      : GaugeCandidate(
          eighths: eighths,
          needleBox: IntRect(0, 0, 10, 10 + eighths),
        ),
);

PumpCandidate p(int ml, int milli, int total, {int dec = 2}) => PumpCandidate(
  litersMl: ml,
  litersDecimals: dec,
  unitPriceMilli: milli,
  totalHalalas: total,
);

void main() {
  group('dashboard', () {
    test('3 equal reads lock, and the third frame is reported', () {
      final s = ReadingStabilizer.dashboard();
      expect(s.add(d(100, 80)).locked, isNull);
      expect(s.add(d(100, 80)).locked, isNull);
      final step = s.add(d(100, 80));
      expect(step.locked, d(100, 80));
      expect(step.frame, 3);
      expect(step.fields[ScanField.odometer], ScanFieldState.locked);
      expect(step.fields[ScanField.dte], ScanFieldState.locked);
    });

    test('a different read on the 2nd frame resets the streak', () {
      final s = ReadingStabilizer.dashboard();
      s.add(d(100, 80));
      s.add(d(101, 80)); // different odometer
      expect(s.add(d(101, 80)).locked, isNull);
      expect(s.add(d(101, 80)).locked, d(101, 80));
    });

    test('a different read on the 3rd frame resets the streak', () {
      final s = ReadingStabilizer.dashboard();
      s.add(d(100, 80));
      s.add(d(100, 80));
      expect(s.add(d(999, 80)).locked, isNull);
      // A lock now needs 3 new equal reads, counting the 999 frame as the first.
      expect(s.add(d(999, 80)).locked, isNull);
      expect(s.add(d(999, 80)).locked, d(999, 80));
    });

    test('a null frame resets the streak', () {
      final s = ReadingStabilizer.dashboard();
      s.add(d(100));
      s.add(d(100));
      s.add(null);
      expect(s.add(d(100)).locked, isNull);
      expect(s.add(d(100)).locked, isNull);
      expect(s.add(d(100)).locked, d(100));
    });

    test('a dashboard with no D.T.E. locks on the odometer alone', () {
      final s = ReadingStabilizer.dashboard();
      s.add(d(100));
      s.add(d(100));
      final step = s.add(d(100));
      expect(step.locked, d(100));
      expect(step.fields.containsKey(ScanField.dte), isFalse);
    });

    test('D.T.E. becomes required once read in any of the last 3 frames', () {
      final s = ReadingStabilizer.dashboard();
      s.add(d(100));
      s.add(d(100, 80)); // D.T.E. seen once
      // Odometer streak is 3 here, but D.T.E. has a streak of 1: no lock.
      expect(s.add(d(100)).locked, isNull);
      // The D.T.E. window (last 3) still contains the 80: still required.
      expect(s.add(d(100)).locked, isNull);
      // Now 3 frames without D.T.E.: it is no longer required.
      expect(s.add(d(100)).locked, d(100));
    });

    test(
      'flickering D.T.E. locks with dteKm null after 6 stable odometers',
      () {
        final s = ReadingStabilizer.dashboard();
        DashboardCandidate? locked;
        var frame = 0;
        final dtes = [80, null, 81, null, 80, 82]; // never 3 equal in a row
        for (final dte in dtes) {
          frame++;
          final step = s.add(d(100, dte));
          locked = step.locked;
          if (frame < 6) expect(locked, isNull, reason: 'frame $frame');
        }
        expect(locked, d(100));
        expect(locked!.dteKm, isNull);
      },
    );

    test('field states go notFound → reading → locked', () {
      final s = ReadingStabilizer.dashboard();
      final a = s.add(null);
      expect(a.fields[ScanField.odometer], ScanFieldState.notFound);
      final b = s.add(d(100));
      expect(b.fields[ScanField.odometer], ScanFieldState.reading);
      s.add(d(100));
      final c = s.add(d(100));
      expect(c.fields[ScanField.odometer], ScanFieldState.locked);
    });

    test('changed is true only when the field states change', () {
      final s = ReadingStabilizer.dashboard();
      expect(s.add(null).changed, isTrue); // first emission
      expect(s.add(null).changed, isFalse);
      expect(s.add(d(100)).changed, isTrue); // notFound → reading
      expect(s.add(d(101)).changed, isFalse); // still reading
      expect(s.add(d(101)).changed, isFalse);
      expect(s.add(d(101)).changed, isTrue); // reading → locked
    });

    test('reset clears everything', () {
      final s = ReadingStabilizer.dashboard();
      s.add(d(100));
      s.add(d(100));
      s.reset();
      expect(s.frames, 0);
      expect(s.add(d(100)).locked, isNull);
      expect(s.add(d(100)).locked, isNull);
      expect(s.add(d(100)).locked, d(100));
    });
  });

  group('dashboard with the fuel gauge (FR-048, R48)', () {
    test('off: the gauge is ignored, as before', () {
      final s = ReadingStabilizer.dashboard();
      s.add(dg(100, 80, 2));
      s.add(dg(100, 80, 3));
      final step = s.add(dg(100, 80, 4));
      expect(step.locked, d(100, 80));
      expect(step.fields.containsKey(ScanField.fuelGauge), isFalse);
    });

    test('a steady gauge locks with the odometer and the D.T.E.', () {
      final s = ReadingStabilizer.dashboard(readGauge: true);
      s.add(dg(100, 80, 3));
      s.add(dg(100, 80, 3));
      final step = s.add(dg(100, 80, 3));
      expect(step.locked?.gauge?.eighths, 3);
      expect(step.locked?.dteKm, 80);
      expect(step.fields[ScanField.fuelGauge], ScanFieldState.locked);
      // The needle box is the locking frame's.
      expect(step.locked?.gauge?.needleBox, const IntRect(0, 0, 10, 13));
    });

    test('a gauge read in the last 3 frames must also be the same', () {
      final s = ReadingStabilizer.dashboard(readGauge: true);
      s.add(dg(100, 80, 3));
      s.add(dg(100, 80, 3));
      final step = s.add(dg(100, 80, 4));
      expect(step.locked, isNull);
      expect(step.fields[ScanField.fuelGauge], ScanFieldState.reading);
    });

    test('a flickering gauge locks without it after 6 stable odometers, '
        'keeping a steady D.T.E.', () {
      final s = ReadingStabilizer.dashboard(readGauge: true);
      for (var i = 0; i < 5; i++) {
        expect(s.add(dg(100, 80, i.isEven ? 2 : 3)).locked, isNull);
      }
      final step = s.add(dg(100, 80, 3));
      expect(step.locked?.odometerKm, 100);
      expect(step.locked?.dteKm, 80);
      expect(step.locked?.gauge, isNull);
      expect(step.fields[ScanField.dte], ScanFieldState.locked);
      expect(step.fields.containsKey(ScanField.fuelGauge), isFalse);
    });

    test('a gauge never read does not hold the lock back', () {
      final s = ReadingStabilizer.dashboard(readGauge: true);
      s.add(dg(100, null, null));
      s.add(dg(100, null, null));
      final step = s.add(dg(100, null, null));
      expect(step.locked, d(100));
    });

    test('a gauge seen once then lost no longer blocks after 3 frames', () {
      final s = ReadingStabilizer.dashboard(readGauge: true);
      s.add(dg(100, 80, 3));
      s.add(dg(100, 80, null));
      expect(s.add(dg(100, 80, null)).locked, isNull);
      expect(s.add(dg(100, 80, null)).locked?.gauge, isNull);
    });
  });

  group('pump', () {
    test('locks only when liters, price and total are each equal 3 times', () {
      final s = ReadingStabilizer.pump();
      s.add(p(44720, 2330, 10420));
      s.add(p(44720, 2330, 10420));
      // The total changes on the 3rd frame: no lock.
      expect(s.add(p(44720, 2330, 10421)).locked, isNull);
      expect(s.add(p(44720, 2330, 10421)).locked, isNull);
      final step = s.add(p(44720, 2330, 10421));
      expect(step.locked?.totalHalalas, 10421);
    });

    test('the lock keeps litersDecimals of the locked frame', () {
      final s = ReadingStabilizer.pump();
      s.add(p(30000, 2330, 6990, dec: 3));
      s.add(p(30000, 2330, 6990, dec: 3));
      final step = s.add(p(30000, 2330, 6990, dec: 3));
      expect(step.locked?.litersDecimals, 3);
    });

    test('equal values with different decimals still count as equal', () {
      final s = ReadingStabilizer.pump();
      s.add(p(30000, 2330, 6990, dec: 2));
      s.add(p(30000, 2330, 6990, dec: 3));
      expect(s.add(p(30000, 2330, 6990, dec: 3)).locked, isNotNull);
    });

    test('all three field chips are reported', () {
      final s = ReadingStabilizer.pump();
      final a = s.add(p(44720, 2330, 10420));
      expect(a.fields.keys.toSet(), {
        ScanField.liters,
        ScanField.unitPrice,
        ScanField.total,
      });
      expect(a.fields.values.toSet(), {ScanFieldState.reading});
    });

    test('a null frame resets the pump streak too', () {
      final s = ReadingStabilizer.pump();
      s.add(p(44720, 2330, 10420));
      s.add(p(44720, 2330, 10420));
      s.add(null);
      expect(s.add(p(44720, 2330, 10420)).locked, isNull);
    });
  });
}
