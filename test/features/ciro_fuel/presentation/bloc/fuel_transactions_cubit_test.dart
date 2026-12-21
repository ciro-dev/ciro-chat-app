import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_transaction.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/person.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/transaction_item.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_transactions_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fake_transactions_repository.dart';

void main() {
  late FakeTransactionsRepository repo;
  late FuelTransactionsCubit cubit;

  setUp(() {
    repo = FakeTransactionsRepository();
    cubit = FuelTransactionsCubit(repo);
  });
  tearDown(() async {
    await cubit.close();
    await repo.close();
  });

  Future<void> pump() => Future<void>.delayed(Duration.zero);

  TransactionHistory some({int shown = 2, int total = 2}) => TransactionHistory(
    totalCount: total,
    items: [for (var n = 1; n <= shown; n++) item(t: tx(id: 't$n'))],
    drivers: const [Person(id: 'd1', name: 'Sara')],
    months: [DateTime.utc(2026, 5)],
  );

  test('follows the cache and refreshes once on open', () async {
    await cubit.open();
    repo.history.add(some());
    await pump();
    expect(cubit.state.loaded, isTrue);
    expect(cubit.state.items, hasLength(2));
    expect(repo.calls, ['refresh']);
    expect(cubit.state.filter.isEmpty, isTrue);
  });

  test('an empty history is "empty", not "no match"', () async {
    await cubit.open();
    repo.history.add(const TransactionHistory());
    await pump();
    expect(cubit.state.isEmpty, isTrue);
    expect(cubit.state.noMatch, isFalse);
  });

  test('a filter that hides everything is "no match"', () async {
    await cubit.open();
    cubit.setCar('c9');
    repo.history.add(some(shown: 0, total: 2));
    await pump();
    expect(cubit.state.noMatch, isTrue);
    expect(cubit.state.isEmpty, isFalse);
  });

  test('each filter is passed to the repository and they combine', () async {
    await cubit.open();
    cubit.setCar('c1');
    cubit.setDriver('d1');
    cubit.setMonth(DateTime.utc(2026, 5));
    cubit.toggleStatuses({PaymentStatus.completed});
    expect(
      repo.filters.last,
      TransactionFilter(
        carId: 'c1',
        driverId: 'd1',
        month: DateTime.utc(2026, 5),
        statuses: const {PaymentStatus.completed},
      ),
    );
    expect(cubit.state.filter, repo.filters.last);
  });

  test('"Waiting" toggles pending and processing together', () async {
    await cubit.open();
    const waiting = {PaymentStatus.pending, PaymentStatus.processing};
    cubit.toggleStatuses(waiting);
    expect(cubit.state.filter.statuses, waiting);
    cubit.toggleStatuses({PaymentStatus.failed});
    expect(cubit.state.filter.statuses, {...waiting, PaymentStatus.failed});
    cubit.toggleStatuses(waiting);
    expect(cubit.state.filter.statuses, {PaymentStatus.failed});
  });

  test('Clear all removes every filter', () async {
    await cubit.open(carId: 'c1');
    cubit.setDriver('d1');
    cubit.toggleStatuses({PaymentStatus.failed});
    cubit.clearAll();
    expect(cubit.state.filter, TransactionFilter.none);
    expect(repo.filters.last, TransactionFilter.none);
  });

  test(
    'a carId from the route starts as a filter and can be removed',
    () async {
      await cubit.open(carId: 'c1');
      expect(cubit.state.filter.carId, 'c1');
      expect(repo.filters.first, const TransactionFilter(carId: 'c1'));
      cubit.setCar(null);
      expect(cubit.state.filter.carId, isNull);
      expect(cubit.state.filter.isEmpty, isTrue);
    },
  );

  test('a driver and a month can be removed one by one', () async {
    await cubit.open();
    cubit.setDriver('d1');
    cubit.setMonth(DateTime.utc(2026, 5));
    cubit.setDriver(null);
    expect(cubit.state.filter.driverId, isNull);
    expect(cubit.state.filter.month, DateTime.utc(2026, 5));
    cubit.setMonth(null);
    expect(cubit.state.filter.isEmpty, isTrue);
  });

  test('offline keeps the cache with "last updated"', () async {
    repo.failure = const FuelFailure(FuelErrorCode.offline);
    repo.syncedAt = DateTime.utc(2026, 5, 1);
    await cubit.open();
    repo.history.add(some());
    await pump();
    expect(cubit.state.offline, isTrue);
    expect(cubit.state.items, hasLength(2));
    expect(cubit.state.syncedAt, DateTime.utc(2026, 5, 1));
  });

  test(
    'another failure is kept for Retry, and a later success clears it',
    () async {
      repo.failure = const FuelFailure(FuelErrorCode.forbidden);
      await cubit.open();
      expect(cubit.state.error, FuelErrorCode.forbidden);
      expect(cubit.state.loaded, isTrue);
      repo.failure = null;
      await cubit.refresh();
      expect(cubit.state.error, isNull);
    },
  );
}
