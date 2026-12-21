import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_prices.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_prices_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fake_transactions_repository.dart';

void main() {
  late FakeStationsRepository repo;
  late FuelPricesCubit cubit;

  setUp(() {
    repo = FakeStationsRepository();
    cubit = FuelPricesCubit(repo);
  });
  tearDown(() async {
    await cubit.close();
    await repo.close();
  });

  Future<void> pump() => Future<void>.delayed(Duration.zero);

  final prices = FuelPrices(
    priceMilli: const {
      FuelType.gasoline91: 2180,
      FuelType.gasoline95: 2330,
      FuelType.gasoline98: 2700,
      FuelType.diesel: 1660,
      FuelType.kerosene: 1040,
    },
    updatedAt: DateTime.utc(2026, 5, 1, 6),
  );

  test('shows the five types and when they were updated', () async {
    repo.synced['prices'] = DateTime.utc(2026, 5, 2);
    await cubit.open();
    repo.prices.add(prices);
    await pump();
    expect(cubit.state.loaded, isTrue);
    expect(
      cubit.state.prices!.priceMilli.keys.toSet(),
      FuelType.values.toSet(),
    );
    expect(cubit.state.prices!.updatedAt, DateTime.utc(2026, 5, 1, 6));
    expect(cubit.state.syncedAt, DateTime.utc(2026, 5, 2));
    expect(repo.calls, ['refreshPrices']);
  });

  test('prices never set: pricesUnavailable and no prices', () async {
    repo.pricesFailure = const FuelFailure(FuelErrorCode.pricesUnavailable);
    await cubit.open();
    expect(cubit.state.error, FuelErrorCode.pricesUnavailable);
    expect(cubit.state.prices, isNull);
    expect(cubit.state.loaded, isTrue);
  });

  test('offline keeps the cached prices', () async {
    repo.pricesFailure = const FuelFailure(FuelErrorCode.offline);
    await cubit.open();
    repo.prices.add(prices);
    await pump();
    expect(cubit.state.offline, isTrue);
    expect(cubit.state.prices, isNotNull);
  });

  test('a later success clears the error', () async {
    repo.pricesFailure = const FuelFailure(FuelErrorCode.offline);
    await cubit.open();
    repo.pricesFailure = null;
    await cubit.refresh();
    expect(cubit.state.error, isNull);
  });
}
