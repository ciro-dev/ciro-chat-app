import 'package:ciro_chat_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/datasources/fuel_local_data_source.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/models/car_model.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/repositories/fuel_transactions_repository_impl.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/repositories/stations_repository_impl.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_transaction.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/transaction_item.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/rules/riyadh_month.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'repo_test_harness.dart';

class _MockAuth extends Mock implements AuthLocalDataSource {}

void main() {
  late RepoHarness h;
  late FuelTransactionsRepositoryImpl repo;

  setUp(() async {
    h = await RepoHarness.create();
    final auth = _MockAuth();
    when(() => auth.getUserId()).thenAnswer((_) async => 'o1');
    repo = FuelTransactionsRepositoryImpl(
      h.transactions,
      h.local,
      auth,
      StationsRepositoryImpl(h.stations, h.local),
    )..now = () => DateTime.utc(2026, 5, 20, 12);
  });
  tearDown(() => h.dispose());

  FuelFailure failureOf(dynamic either) =>
      either.match((f) => f, (_) => throw StateError('expected a failure'))
          as FuelFailure;

  /// `GET /ciro-fuel-transactions/me`, one page (API.md §10).
  void list(List<Map<String, dynamic>> txs) =>
      h.adapter.on('GET /ciro-fuel-transactions/me', page(txs));

  Future<TransactionHistory> history([
    TransactionFilter f = TransactionFilter.none,
  ]) async {
    await settle();
    return repo.watchHistory(f).first;
  }

  Future<List<String>> ids([
    TransactionFilter f = TransactionFilter.none,
  ]) async => [for (final i in (await history(f)).items) i.transaction.id];

  group('refresh and order', () {
    test('lists newest first even though the server does not sort', () async {
      list([
        txJson(id: 'old', createdAt: '2026-05-01T08:00:00.000Z'),
        txJson(id: 'new', createdAt: '2026-05-12T08:00:00.000Z'),
        txJson(id: 'mid', createdAt: '2026-05-05T08:00:00.000Z'),
      ]);
      expect((await repo.refresh()).isRight(), isTrue);
      expect(await ids(), ['new', 'mid', 'old']);
      expect(await repo.lastSyncedAt(), isNotNull);
    });

    test(
      'another owner\'s rows are not in my history and survive a refresh',
      () async {
        await h.local.upsert(FuelTable.transactions, [
          {
            'id': 'theirs',
            'owner_id': 'o9',
            'car_id': 'cx',
            'driver_id': 'o1',
            'station_id': 'st1',
            'verification_id': 'v-theirs',
            'fuel_type': 'diesel',
            'amount_halalas': 500,
            'liters_ml': 1000,
            'status': 'completed',
            'created_at': '2026-05-02T08:00:00.000Z',
            'updated_at': '2026-05-02T08:00:00.000Z',
            'synced_at': 1,
          },
        ]);
        list([txJson(id: 'mine')]);
        await repo.refresh();
        expect(await ids(), ['mine']);
        expect(
          await h.local.read(
            FuelTable.transactions,
            where: 'id = ?',
            whereArgs: ['theirs'],
          ),
          hasLength(1),
        );
      },
    );

    test('a transaction missing from a refresh is dropped', () async {
      list([txJson(id: 'a'), txJson(id: 'b')]);
      await repo.refresh();
      list([txJson(id: 'a')]);
      await repo.refresh();
      expect(await ids(), ['a']);
    });

    test('a status never moves backward', () async {
      list([txJson(id: 'a', status: 'completed')]);
      await repo.refresh();
      list([txJson(id: 'a', status: 'pending')]);
      await repo.refresh();
      expect(
        (await history()).items.single.transaction.status,
        PaymentStatus.completed,
      );
    });

    test('offline: the failure is offline and the cache stays', () async {
      list([txJson(id: 'a')]);
      await repo.refresh();
      h.adapter.on('GET /ciro-fuel-transactions/me', Reply.offline());
      expect(failureOf(await repo.refresh()).code, FuelErrorCode.offline);
      expect(await ids(), ['a']);
    });

    test('403 is forbidden and 404 is notFound', () async {
      h.adapter.on(
        'GET /ciro-fuel-transactions/me',
        Reply.error(403, 'Forbidden'),
      );
      expect(failureOf(await repo.refresh()).code, FuelErrorCode.forbidden);
      h.adapter.on(
        'GET /ciro-fuel-transactions/me',
        Reply.error(404, 'Owner not found'),
      );
      expect(failureOf(await repo.refresh()).code, FuelErrorCode.notFound);
    });

    test('every page is read, and amountHalalas is the amount', () async {
      h.adapter.routes['GET /ciro-fuel-transactions/me'] = (o) =>
          o.queryParameters['cursor'] == null
          ? page([
              txJson(id: 'a', extra: {'amountHalalas': 10421}),
            ], 'p2')
          : page([txJson(id: 'b', createdAt: '2026-05-09T08:00:00.000Z')]);
      await repo.refresh();
      final h2 = await history();
      expect(h2.items.map((i) => i.transaction.id), ['a', 'b']);
      expect(h2.items.first.transaction.amountHalalas, 10421);
    });

    test('an unknown status is skipped, the rest are kept', () async {
      list([txJson(id: 'a'), txJson(id: 'b', status: 'refunded')]);
      await repo.refresh();
      expect(await ids(), ['a']);
    });
  });

  group('filters', () {
    setUp(() async {
      list([
        txJson(
          id: 't1',
          carId: 'c1',
          driverId: 'd1',
          status: 'completed',
          createdAt: '2026-05-10T08:00:00.000Z',
        ),
        txJson(
          id: 't2',
          carId: 'c1',
          driverId: 'd2',
          status: 'failed',
          createdAt: '2026-05-11T08:00:00.000Z',
        ),
        txJson(
          id: 't3',
          carId: 'c2',
          driverId: 'd1',
          status: 'pending',
          createdAt: '2026-04-20T08:00:00.000Z',
        ),
        txJson(
          id: 't4',
          carId: 'c2',
          driverId: 'd2',
          status: 'processing',
          createdAt: '2026-04-21T08:00:00.000Z',
        ),
      ]);
      await repo.refresh();
    });

    test('by car', () async {
      expect(await ids(const TransactionFilter(carId: 'c1')), ['t2', 't1']);
    });

    test('by driver', () async {
      expect(await ids(const TransactionFilter(driverId: 'd1')), ['t1', 't3']);
    });

    test('by month', () async {
      expect(await ids(TransactionFilter(month: DateTime.utc(2026, 4))), [
        't4',
        't3',
      ]);
      expect(await ids(TransactionFilter(month: DateTime.utc(2026, 5))), [
        't2',
        't1',
      ]);
    });

    test('by a status set', () async {
      expect(
        await ids(
          const TransactionFilter(
            statuses: {PaymentStatus.pending, PaymentStatus.processing},
          ),
        ),
        ['t4', 't3'],
      );
      expect(
        await ids(const TransactionFilter(statuses: {PaymentStatus.failed})),
        ['t2'],
      );
    });

    test('combined', () async {
      expect(
        await ids(
          TransactionFilter(
            carId: 'c1',
            month: DateTime.utc(2026, 5),
            statuses: const {PaymentStatus.completed, PaymentStatus.failed},
          ),
        ),
        ['t2', 't1'],
      );
      expect(
        await ids(
          const TransactionFilter(
            carId: 'c1',
            driverId: 'd1',
            statuses: {PaymentStatus.failed},
          ),
        ),
        isEmpty,
      );
    });

    test(
      'totalCount ignores the filter and options list what exists',
      () async {
        final v = await history(const TransactionFilter(carId: 'c2'));
        expect(v.items, hasLength(2));
        expect(v.totalCount, 4);
        expect(v.months, [DateTime.utc(2026, 5), DateTime.utc(2026, 4)]);
        expect([for (final d in v.drivers) d.id]..sort(), ['d1', 'd2']);
      },
    );

    test('Asia/Riyadh month boundaries', () async {
      // 2026-04-30T21:00Z is 2026-05-01 00:00 in Riyadh.
      list([
        txJson(id: 'edge-may', createdAt: '2026-04-30T21:00:00.000Z'),
        txJson(id: 'edge-apr', createdAt: '2026-04-30T20:59:59.000Z'),
        txJson(id: 'edge-jun', createdAt: '2026-05-31T21:00:00.000Z'),
      ]);
      await repo.refresh();
      expect(await ids(TransactionFilter(month: DateTime.utc(2026, 5))), [
        'edge-may',
      ]);
      expect(await ids(TransactionFilter(month: DateTime.utc(2026, 4))), [
        'edge-apr',
      ]);
      expect(await ids(TransactionFilter(month: DateTime.utc(2026, 6))), [
        'edge-jun',
      ]);
    });
  });

  group('monthly totals', () {
    test('count completed payments of this Riyadh month only', () async {
      list([
        txJson(
          id: 'a',
          status: 'completed',
          amountPaid: 100,
          amountRefueled: 40,
        ),
        txJson(
          id: 'b',
          status: 'completed',
          amountPaid: 50.5,
          amountRefueled: 20.25,
          createdAt: '2026-05-15T08:00:00.000Z',
        ),
        txJson(id: 'c', status: 'failed', amountPaid: 70, amountRefueled: 30),
        txJson(id: 'd', status: 'pending', amountPaid: 70, amountRefueled: 30),
        txJson(
          id: 'e',
          status: 'processing',
          amountPaid: 70,
          amountRefueled: 30,
        ),
        txJson(id: 'f', status: 'canceled', amountPaid: 70, amountRefueled: 30),
        txJson(
          id: 'g',
          status: 'completed',
          amountPaid: 999,
          amountRefueled: 99,
          createdAt: '2026-04-30T20:00:00.000Z',
        ),
      ]);
      await repo.refresh();
      await settle();
      final t = await repo.watchMonthlyTotals().first;
      expect(t.spentHalalas, 15050);
      expect(t.litersMl, 60250);
    });

    test('nothing yet is zero', () async {
      await settle();
      final t = await repo.watchMonthlyTotals().first;
      expect(t, const MonthlyTotals());
    });

    test('a payment that completes moves into the totals', () async {
      list([txJson(id: 'a', status: 'pending')]);
      await repo.refresh();
      await settle();
      expect((await repo.watchMonthlyTotals().first).spentHalalas, 0);
      list([txJson(id: 'a', status: 'completed')]);
      await repo.refresh();
      await settle();
      expect((await repo.watchMonthlyTotals().first).spentHalalas, 10420);
    });
  });

  group('names', () {
    test('are joined from cars, people and stations', () async {
      await h.local.upsert(FuelTable.cars, [
        CarModel.toRow(CarModel.fromJson(carJson(ownerId: 'o1'))),
      ]);
      await h.local.upsert(FuelTable.people, [
        {'id': 'd1', 'name': 'Sara', 'avatar_url': null, 'synced_at': 1},
      ]);
      await h.local.upsert(FuelTable.stations, [
        {
          'id': 'st1',
          'name': 'Ciro Station',
          'address': 'Riyadh',
          'lat': 24.7,
          'lng': 46.7,
          'fuel_types': '["gasoline_95"]',
          'is_active': 1,
          'synced_at': 1,
        },
      ]);
      list([txJson()]);
      await repo.refresh();
      final item = (await history()).items.single;
      expect(item.car!.brand, 'Toyota');
      expect(item.driver!.name, 'Sara');
      expect(item.station!.name, 'Ciro Station');
      expect((await history()).cars.single.id, 'c1');
    });

    test('without a cache they are null, never a crash', () async {
      list([txJson()]);
      await repo.refresh();
      final item = (await history()).items.single;
      expect(item.car, isNull);
      expect(item.driver, isNull);
      expect((await history()).drivers.single.id, 'd1');
      expect(item.station, isNull);
    });
  });

  group('station names', () {
    test('a refresh fetches the stations when one is not cached', () async {
      h.adapter.on('GET /stations', page([stationJson()]));
      list([txJson()]);
      await repo.refresh();
      expect(h.adapter.calls, contains('GET /stations'));
      expect((await history()).items.single.station!.name, 'Ciro Station');
    });

    test('a failing stations call does not fail the refresh', () async {
      h.adapter.on('GET /stations', Reply.offline());
      list([txJson()]);
      expect((await repo.refresh()).isRight(), isTrue);
      expect(await ids(), ['t1']);
    });

    test('cached stations are not fetched again', () async {
      h.adapter.on('GET /stations', page([stationJson()]));
      list([txJson()]);
      await repo.refresh();
      h.adapter.calls.clear();
      await repo.refresh();
      expect(h.adapter.calls, isNot(contains('GET /stations')));
    });
  });

  group('one transaction', () {
    Map<String, dynamic> detailBody({String status = 'completed'}) => txJson(
      status: status,
      extra: {
        'car': {
          'id': 'c1',
          'brand': 'Toyota',
          'model': 'Camry',
          'licensePlate': 'ABC1234',
        },
        'driver': {'id': 'd1', 'name': 'Sara'},
        'station': {'id': 'st1', 'name': 'Ciro Station', 'address': 'Olaya'},
        'unitPrice': 2.33,
        'evidence': {
          'dashboardBefore': true,
          'pump': true,
          'dashboardAfter': true,
        },
      },
    );

    test('the detail is cached and names come from it', () async {
      h.adapter.on('GET /ciro-fuel-transactions/t1', Reply.ok(detailBody()));
      final r = await repo.refreshTransaction('t1');
      expect(r.isRight(), isTrue);
      await settle();
      final item = (await repo.watchTransaction('t1').first)!;
      expect(item.car!.brand, 'Toyota');
      expect(item.driver!.name, 'Sara');
      expect(item.station!.name, 'Ciro Station');
      expect(item.transaction.detail!.evidence.length, 3);
    });

    test('a list refresh keeps the cached detail', () async {
      h.adapter.on('GET /ciro-fuel-transactions/t1', Reply.ok(detailBody()));
      await repo.refreshTransaction('t1');
      list([txJson()]);
      await repo.refresh();
      await settle();
      expect(
        (await repo.watchTransaction('t1').first)!.transaction.detail,
        isNotNull,
      );
    });

    test('a cached later status wins over a detail that is behind', () async {
      list([txJson(status: 'completed')]);
      await repo.refresh();
      h.adapter.on(
        'GET /ciro-fuel-transactions/t1',
        Reply.ok(detailBody(status: 'pending')),
      );
      await repo.refreshTransaction('t1');
      await settle();
      final t = (await repo.watchTransaction('t1').first)!.transaction;
      expect(t.status, PaymentStatus.completed);
      expect(t.detail, isNotNull);
    });

    test('404 is notFound, 403 is forbidden, offline is offline', () async {
      h.adapter.on(
        'GET /ciro-fuel-transactions/t1',
        Reply.error(404, 'Fuel transaction not found'),
      );
      expect(
        failureOf(await repo.refreshTransaction('t1')).code,
        FuelErrorCode.notFound,
      );
      h.adapter.on(
        'GET /ciro-fuel-transactions/t1',
        Reply.error(403, 'Forbidden'),
      );
      expect(
        failureOf(await repo.refreshTransaction('t1')).code,
        FuelErrorCode.forbidden,
      );
      h.adapter.on('GET /ciro-fuel-transactions/t1', Reply.offline());
      expect(
        failureOf(await repo.refreshTransaction('t1')).code,
        FuelErrorCode.offline,
      );
    });

    test('a transaction nobody cached is null', () async {
      await settle();
      expect(await repo.watchTransaction('zz').first, isNull);
    });
  });

  group('riyadhMonthOf', () {
    test('UTC+3 boundaries', () {
      expect(
        riyadhMonthOf(DateTime.utc(2026, 4, 30, 21)),
        DateTime.utc(2026, 5),
      );
      expect(
        riyadhMonthOf(DateTime.utc(2026, 4, 30, 20, 59)),
        DateTime.utc(2026, 4),
      );
      expect(
        riyadhMonthOf(DateTime.utc(2026, 12, 31, 21)),
        DateTime.utc(2027, 1),
      );
    });
  });
}
