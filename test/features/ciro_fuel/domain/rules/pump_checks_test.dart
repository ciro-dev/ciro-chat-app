import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_prices.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/station.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/rules/pump_checks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  PumpReading reading({int ml = 44720, int milli = 2330, int total = 10420}) =>
      PumpReading(
        litersMl: ml,
        litersDecimals: 2,
        unitPriceMilli: milli,
        totalHalalas: total,
      );

  Station station(Set<FuelType> types) => Station(
    id: 's',
    name: 'n',
    address: 'a',
    lat: 0,
    lng: 0,
    fuelTypes: types,
    isActive: true,
  );

  final prices = FuelPrices(
    priceMilli: const {FuelType.gasoline95: 2330, FuelType.diesel: 1660},
    updatedAt: DateTime(2026),
  );

  Set<PumpWarning> run(
    PumpReading r, {
    FuelType fuel = FuelType.gasoline95,
    int tank = 60000,
    Station? st,
    FuelPrices? p,
  }) => PumpChecks.warnings(
    r,
    carFuel: fuel,
    tankCapacityMl: tank,
    station: st,
    prices: p,
  );

  test('44.72 L × 2.33 = 104.20 gives no warning', () {
    expect(
      run(reading(), st: station({FuelType.gasoline95}), p: prices),
      isEmpty,
    );
  });

  test('the total uses (ml × milli + 5000) ~/ 10000', () {
    expect(totalHalalasFor(44720, 2330), 10420);
    expect(totalHalalasFor(1000, 2335), 234); // 233.5 rounds half up
    expect(totalHalalasFor(1, 2330), 0);
  });

  test('stationFuelUnsupported alone', () {
    expect(run(reading(), st: station({FuelType.diesel}), p: prices), {
      PumpWarning.stationFuelUnsupported,
    });
  });

  test('litersOverTank alone', () {
    expect(
      run(
        reading(ml: 44720),
        tank: 40000,
        st: station({FuelType.gasoline95}),
        p: prices,
      ),
      {PumpWarning.litersOverTank},
    );
  });

  test('priceMismatch (and the total follows the published price)', () {
    // Pump shows 2.40; published is 2.33. 44.72 × 2.40 = 107.33 as shown.
    final w = run(
      reading(milli: 2400, total: 10733),
      st: station({FuelType.gasoline95}),
      p: prices,
    );
    expect(w, contains(PumpWarning.priceMismatch));
    expect(w, contains(PumpWarning.totalMismatch));
  });

  test('totalMismatch alone', () {
    expect(
      run(reading(total: 10500), st: station({FuelType.gasoline95}), p: prices),
      {PumpWarning.totalMismatch},
    );
  });

  test('warnings can come together', () {
    final w = run(
      reading(ml: 90000, milli: 2400, total: 1),
      st: station({FuelType.diesel}),
      p: prices,
    );
    expect(w, {
      PumpWarning.stationFuelUnsupported,
      PumpWarning.litersOverTank,
      PumpWarning.priceMismatch,
      PumpWarning.totalMismatch,
    });
  });

  test('a missing station or price list skips that check', () {
    expect(run(reading()), isEmpty);
    // Without prices the total is checked against the pump's own price.
    expect(run(reading(total: 10500)), {PumpWarning.totalMismatch});
    expect(
      run(reading(milli: 9999)),
      isNot(contains(PumpWarning.priceMismatch)),
    );
  });
}
