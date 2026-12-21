import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_estimate.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_prices.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/stations_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_to_ask_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class _Stations extends Mock implements StationsRepository {}

/// The fueling screen's price and estimate (FR-037, PU-041).
void main() {
  late _Stations stations;
  final updated = DateTime.utc(2026, 12, 1);

  setUp(() {
    stations = _Stations();
    when(stations.refreshPrices).thenAnswer(
      (_) async => right(
        FuelPrices(
          priceMilli: const {FuelType.gasoline95: 2330},
          updatedAt: updated,
        ),
      ),
    );
  });

  test('the price, and the estimate from the tank and the level', () async {
    final c = FuelToAskCubit(stations);
    await c.load(FuelType.gasoline95, capacityMl: 60000, levelBeforeMl: 15000);
    expect(
      c.state,
      FuelToAskReady(
        priceMilli: 2330,
        updatedAt: updated,
        estimate: const FuelEstimate(expectedMl: 45000, amountHalalas: 10485),
      ),
    );
    await c.close();
  });

  test('no capacity, no level, or a full tank: no estimate', () async {
    final c = FuelToAskCubit(stations);
    for (final (cap, level) in [(null, 15000), (60000, null), (60000, 60000)]) {
      await c.load(FuelType.gasoline95, capacityMl: cap, levelBeforeMl: level);
      final s = c.state as FuelToAskReady;
      expect(s.priceMilli, 2330);
      expect(s.estimate, isNull, reason: '$cap / $level');
    }
    await c.close();
  });

  test('no price: an error, never an estimate', () async {
    when(
      stations.refreshPrices,
    ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
    final c = FuelToAskCubit(stations);
    await c.load(FuelType.gasoline95, capacityMl: 60000, levelBeforeMl: 0);
    expect(c.state, const FuelToAskError(FuelErrorCode.offline));
    await c.close();
  });
}
