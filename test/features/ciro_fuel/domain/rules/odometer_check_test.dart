import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/rules/odometer_check.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DashboardReading r(int km) => DashboardReading(odometerKm: km);

  test(
    'a drop warns',
    () => expect(OdometerCheck.looksMisread(r(1000), r(999)), isTrue),
  );
  test('equal or higher does not', () {
    expect(OdometerCheck.looksMisread(r(1000), r(1000)), isFalse);
    expect(OdometerCheck.looksMisread(r(1000), r(1012)), isFalse);
  });
  test('skipped when either reading is null', () {
    expect(OdometerCheck.looksMisread(null, r(5)), isFalse);
    expect(OdometerCheck.looksMisread(r(5), null), isFalse);
    expect(OdometerCheck.looksMisread(null, null), isFalse);
  });

  group('below the registered kilometers (FR-049)', () {
    test('a reading below the car\'s registered km warns', () {
      expect(OdometerCheck.belowRegistered(r(482), 48000), isTrue);
    });
    test('equal or higher does not', () {
      expect(OdometerCheck.belowRegistered(r(48000), 48000), isFalse);
      expect(OdometerCheck.belowRegistered(r(48215), 48000), isFalse);
    });
    test('no check when the km are not registered (0 or null)', () {
      expect(OdometerCheck.belowRegistered(r(5), 0), isFalse);
      expect(OdometerCheck.belowRegistered(r(5), null), isFalse);
    });
    test('no check without a reading', () {
      expect(OdometerCheck.belowRegistered(null, 48000), isFalse);
    });
  });
}
