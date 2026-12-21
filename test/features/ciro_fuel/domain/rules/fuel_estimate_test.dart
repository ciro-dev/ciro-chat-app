import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_estimate.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/rules/fuel_estimate.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/rules/pump_checks.dart';
import 'package:flutter_test/flutter_test.dart';

/// PU-041, research R41: the expected quantity and amount on the fueling
/// screen. Never sent, never checked.
void main() {
  test('a 60 L tank at 15 L → 45 L and its price, rounded as the backend', () {
    final e = fuelEstimate(60000, 15000, 2330);
    expect(e, isNotNull);
    expect(e!.expectedMl, 45000);
    expect(e.amountHalalas, totalHalalasFor(45000, 2330));
    expect(e, FuelEstimate(expectedMl: 45000, amountHalalas: 10485));
  });

  test('any missing input → null', () {
    expect(fuelEstimate(null, 15000, 2330), isNull);
    expect(fuelEstimate(60000, null, 2330), isNull);
    expect(fuelEstimate(60000, 15000, null), isNull);
  });

  test('a full tank, or a level above the capacity → null', () {
    expect(fuelEstimate(60000, 60000, 2330), isNull);
    expect(fuelEstimate(60000, 61000, 2330), isNull);
  });

  test('an empty tank → the whole capacity', () {
    expect(fuelEstimate(50000, 0, 2180)!.expectedMl, 50000);
  });
}
