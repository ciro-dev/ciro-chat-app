import 'dart:async';

import 'package:ciro_chat_app/features/ciro_fuel/data/realtime/fuel_event_bus.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_session.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/person.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/cars_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/fuel_preferences_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/fuel_session_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_home_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import '../fake_drivers_repository.dart';
import '../fake_transactions_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_transaction.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/transaction_item.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements FuelSessionRepository {}

class _Cars extends Mock implements CarsRepository {}

/// In memory, like the phone's `fuel_prefs` row.
class _Prefs implements FuelPreferencesRepository {
  FuelHomeSide? saved;

  @override
  Future<FuelHomeSide?> homeSide() async => saved;

  @override
  Future<void> saveHomeSide(FuelHomeSide side) async => saved = side;
}

void main() {
  late _Repo repo;
  late _Cars cars;
  late FakeDriversRepository drivers;
  late FakeTransactionsRepository txs;
  late FuelEventBus bus;
  late _Prefs prefs;
  late StreamController<List<Car>> drivingStream;
  late StreamController<List<Car>> carStream;
  final updated = DateTime.utc(2026, 5, 1, 8);

  StartedSession started(SessionStatus s) => StartedSession(
    session: FuelSession(
      id: 'v1',
      carId: 'c1',
      driverId: 'd1',
      stationId: 'st1',
      status: s,
      createdAt: updated,
      updatedAt: updated,
    ),
  );

  FuelHomeCubit cubit({Duration since = const Duration(minutes: 5)}) =>
      FuelHomeCubit(repo, cars, drivers, txs, bus, prefs)
        ..now = () => updated.add(since);

  setUp(() {
    repo = _Repo();
    cars = _Cars();
    drivers = FakeDriversRepository();
    txs = FakeTransactionsRepository();
    bus = FuelEventBus();
    prefs = _Prefs();
    drivingStream = StreamController<List<Car>>.broadcast();
    carStream = StreamController<List<Car>>.broadcast();
    when(() => cars.watchDrivingCars()).thenAnswer((_) => drivingStream.stream);
    when(
      () => cars.refreshDrivingCars(),
    ).thenAnswer((_) async => right(<Car>[]));
    when(() => repo.restoreActive()).thenAnswer((_) async => right(null));
    when(() => repo.cachedActive()).thenAnswer((_) async => null);
    when(() => cars.watchOwnedCars()).thenAnswer((_) => carStream.stream);
    when(() => cars.refreshOwnedCars()).thenAnswer((_) async => right(<Car>[]));
    when(() => cars.lastSyncedAt()).thenAnswer((_) async => null);
  });

  tearDown(() async {
    await carStream.close();
    await drivingStream.close();
    await drivers.close();
    await txs.close();
  });

  Car aCar(String id) => Car(
    id: id,
    ownerId: 'o1',
    relation: CarRelation.owner,
    brand: 'Toyota',
    model: 'Camry',
    licensePlate: 'ABD1234',
    vehicleCategory: VehicleCategory.sedan,
    updatedAt: updated,
  );

  group('owner cars', () {
    test(
      'the cars come from the cache stream, and an empty list is "no cars"',
      () async {
        final c = cubit();
        await c.load();
        carStream.add([]);
        await Future<void>.delayed(Duration.zero);
        expect(c.state.carsLoaded, isTrue);
        expect(c.state.cars, isEmpty);
        carStream.add([aCar('c1'), aCar('c2')]);
        await Future<void>.delayed(Duration.zero);
        expect(c.state.cars.map((x) => x.id), ['c1', 'c2']);
        await c.close();
      },
    );

    test(
      'a refresh only asks the repository; the screen follows the stream',
      () async {
        final c = cubit();
        await c.load();
        verify(() => cars.refreshOwnedCars()).called(1);
        expect(
          c.state.cars,
          isEmpty,
          reason: 'a refresh result is not used directly',
        );
        await c.close();
      },
    );

    test('offline keeps the cache and shows last updated', () async {
      final synced = DateTime.utc(2026, 5, 1, 7);
      when(
        () => cars.refreshOwnedCars(),
      ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
      when(() => cars.lastSyncedAt()).thenAnswer((_) async => synced);
      final c = cubit();
      await c.load();
      carStream.add([aCar('c1')]);
      await Future<void>.delayed(Duration.zero);
      await c.refreshCars();
      expect(c.state.offline, isTrue);
      expect(c.state.carsSyncedAt, synced);
      expect(c.state.cars, hasLength(1));
      await c.close();
    });

    test('an error shows Retry, and Retry clears it', () async {
      when(
        () => cars.refreshOwnedCars(),
      ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.unknown)));
      final c = cubit();
      await c.load();
      await c.refreshCars();
      expect(c.state.carsError, FuelErrorCode.unknown);
      expect(c.state.offline, isFalse);

      when(
        () => cars.refreshOwnedCars(),
      ).thenAnswer((_) async => right(<Car>[]));
      await c.refreshCars();
      expect(c.state.carsError, isNull);
      await c.close();
    });

    test('closing stops listening to the cache', () async {
      final c = cubit();
      await c.load();
      await c.close();
      expect(carStream.hasListener, isFalse);
    });
  });

  test('no session → no banner, loading ends', () async {
    when(() => repo.cachedActive()).thenAnswer((_) async => null);
    final c = cubit();
    await c.load();
    expect(c.state.active, isNull);
    expect(c.state.loading, isFalse);
  });

  test('an open session shows the banner from the cache at once', () async {
    when(
      () => repo.cachedActive(),
    ).thenAnswer((_) async => started(SessionStatus.pumpDone));
    final c = cubit();
    final seen = <FuelHomeState>[];
    c.stream.listen(seen.add);
    await c.load();
    expect(c.state.active?.session.id, 'v1');
    expect(seen.first.active, isNotNull, reason: 'before the server answers');
    expect(seen.first.loading, isTrue);
  });

  test('a session found on the server (B-13) shows the banner', () async {
    var calls = 0;
    when(() => repo.cachedActive()).thenAnswer(
      (_) async => ++calls == 1 ? null : started(SessionStatus.tagScanned),
    );
    final c = cubit();
    await c.load();
    verify(() => repo.restoreActive()).called(1);
    expect(c.state.active, isNotNull);
  });

  for (final s in [
    SessionStatus.accepted,
    SessionStatus.rejected,
    SessionStatus.expired,
    SessionStatus.canceled,
  ]) {
    test('a final session ($s) hides the banner', () async {
      when(() => repo.cachedActive()).thenAnswer((_) async => started(s));
      final c = cubit();
      await c.load();
      expect(c.state.active, isNull);
    });
  }

  test('an open session past 30 minutes hides the banner', () async {
    when(
      () => repo.cachedActive(),
    ).thenAnswer((_) async => started(SessionStatus.pumpDone));
    final c = cubit(since: const Duration(minutes: 31));
    await c.load();
    expect(c.state.active, isNull);
  });

  test('offline restore keeps the cached banner', () async {
    when(
      () => repo.cachedActive(),
    ).thenAnswer((_) async => started(SessionStatus.pumpDone));
    when(
      () => repo.restoreActive(),
    ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
    final c = cubit();
    await c.load();
    expect(c.state.active, isNotNull);
    expect(c.state.loading, isFalse);
  });

  group('driver side', () {
    test(
      'cars I drive, and pending invitations, follow their caches',
      () async {
        final c = cubit();
        await c.load();
        drivingStream.add([
          Car(
            id: 'x1',
            ownerId: 'o9',
            relation: CarRelation.driver,
            brand: 'Kia',
            model: 'Rio',
            licensePlate: 'JKL1111',
            vehicleCategory: VehicleCategory.sedan,
            updatedAt: updated,
          ),
        ]);
        drivers.received.add([
          invitation(),
          invitation(id: 'i2', status: InvitationStatus.accepted),
        ]);
        drivers.sent.add([
          invitation(id: 's1', direction: InvitationDirection.sent),
        ]);
        await Future<void>.delayed(Duration.zero);
        expect(c.state.drivingCars.single.id, 'x1');
        expect(c.state.pendingInvitations, 1);
        expect(c.state.sentPending, 1);
        await c.close();
      },
    );

    test('the drivers row counts distinct drivers across my cars', () async {
      final c = cubit();
      await c.load();
      carStream.add([
        aCar('c1').copyWith(driverIds: ['d1', 'd2']),
        aCar('c2').copyWith(driverIds: ['d2']),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(c.state.driversCount, 2);
      await c.close();
    });

    test(
      'the drivers row gets names from the cache and categories from my cars',
      () async {
        final c = cubit();
        await c.load();
        carStream.add([
          aCar('c1').copyWith(
            driverIds: ['d1', 'd2'],
            ownershipCategory: OwnershipCategory.family,
          ),
          aCar('c2').copyWith(
            driverIds: ['d2'],
            ownershipCategory: OwnershipCategory.business,
          ),
        ]);
        drivers.people.add({'d1': const Person(id: 'd1', name: 'Sara')});
        await Future<void>.delayed(Duration.zero);
        expect(c.state.driverIds, ['d1', 'd2']);
        expect(c.state.people['d1']?.name, 'Sara');
        expect(c.state.categoriesOf('d1'), [OwnershipCategory.family]);
        expect(c.state.categoriesOf('d2'), [
          OwnershipCategory.family,
          OwnershipCategory.business,
        ]);
        await c.close();
      },
    );

    test(
      'a refresh also asks for the cars I drive and my invitations',
      () async {
        final c = cubit();
        await c.load();
        verify(() => cars.refreshDrivingCars()).called(1);
        expect(drivers.calls, contains('refresh'));
        await c.close();
      },
    );
  });

  group('spending (FR-083)', () {
    test('shows this month\'s totals from the repository stream', () async {
      final c = cubit();
      await c.load();
      expect(c.state.monthly, const MonthlyTotals());
      txs.totals.add(const MonthlyTotals(spentHalalas: 15050, litersMl: 60250));
      await Future<void>.delayed(Duration.zero);
      expect(c.state.monthly.spentHalalas, 15050);
      expect(c.state.monthly.litersMl, 60250);
      await c.close();
    });

    test('keeps only the 3 most recent transactions', () async {
      final c = cubit();
      await c.load();
      txs.history.add(
        TransactionHistory(
          totalCount: 5,
          items: [
            for (final n in [1, 2, 3, 4, 5]) item(t: tx(id: 't$n')),
          ],
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        [for (final i in c.state.recent) i.transaction.id],
        ['t1', 't2', 't3'],
      );
      await c.close();
    });

    test(
      'a refresh also asks for the transactions, and a failure there is silent',
      () async {
        txs.failure = const FuelFailure(FuelErrorCode.offline);
        final c = cubit();
        await c.load();
        await c.refreshCars();
        expect(txs.calls, contains('refresh'));
        expect(c.state.carsError, isNull);
        await c.close();
      },
    );
  });

  group('unpaid fuelings (FR-055)', () {
    TransactionHistory history(List<FuelTransaction> list) =>
        TransactionHistory(
          totalCount: list.length,
          items: [for (final t in list) item(t: t)],
        );

    final recent = updated.subtract(const Duration(days: 1));

    // Any failed payment: the owner's response has no reason (API.md §10).
    test(
      'lists every failed payment within 7 days, whatever the reason',
      () async {
        final c = cubit();
        await c.load();
        txs.history.add(
          history([
            tx(
              id: 'a',
              status: PaymentStatus.failed,
              reason: PaymentFailureReason.insufficientBalance,
              at: recent,
            ),
            tx(
              id: 'b',
              status: PaymentStatus.failed,
              reason: PaymentFailureReason.transferError,
              at: recent,
            ),
            tx(id: 'e', status: PaymentStatus.failed, at: recent),
            tx(id: 'c', status: PaymentStatus.completed, at: recent),
            tx(
              id: 'd',
              status: PaymentStatus.failed,
              reason: PaymentFailureReason.insufficientBalance,
              at: updated.subtract(const Duration(days: 9)),
            ),
          ]),
        );
        await Future<void>.delayed(Duration.zero);
        expect(
          [for (final i in c.state.unpaid) i.transaction.id],
          ['a', 'b', 'e'],
        );
        await c.close();
      },
    );

    test('dismiss hides the banner; a new failure brings it back', () async {
      final c = cubit();
      await c.load();
      final a = tx(
        id: 'a',
        status: PaymentStatus.failed,
        reason: PaymentFailureReason.insufficientBalance,
        at: recent,
      );
      txs.history.add(history([a]));
      await Future<void>.delayed(Duration.zero);
      expect(c.state.unpaid, hasLength(1));
      c.dismissUnpaid();
      expect(c.state.unpaid, isEmpty);
      final b = tx(
        id: 'b',
        status: PaymentStatus.failed,
        reason: PaymentFailureReason.insufficientBalance,
        at: recent,
      );
      txs.history.add(history([b, a]));
      await Future<void>.delayed(Duration.zero);
      expect([for (final i in c.state.unpaid) i.transaction.id], ['b']);
      await c.close();
    });
  });

  group('push events', () {
    test(
      'a push refreshes from the server and writes nothing itself',
      () async {
        final c = cubit();
        await c.load();
        txs.calls.clear();
        clearInteractions(cars);
        bus.notifyChanged();
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        verify(() => cars.refreshOwnedCars()).called(1);
        expect(txs.calls, contains('refresh'));
        await c.close();
      },
    );

    test('after close a push does nothing', () async {
      final c = cubit();
      await c.load();
      await c.close();
      clearInteractions(cars);
      bus.notifyChanged();
      await Future<void>.delayed(Duration.zero);
      verifyNever(() => cars.refreshOwnedCars());
    });
  });

  group('home sides (FR-002, R-17)', () {
    Car driven(String id) => Car(
      id: id,
      ownerId: 'o9',
      relation: CarRelation.driver,
      brand: 'Kia',
      model: 'Rio',
      licensePlate: 'JKL1111',
      vehicleCategory: VehicleCategory.sedan,
      updatedAt: updated,
    );

    test('nothing owned or driven: owner side alone, no switch', () {
      const s = FuelHomeState(carsLoaded: true);
      expect(s.hasOwnerSide, isTrue);
      expect(s.hasDriverSide, isFalse);
      expect(s.showSideSwitch, isFalse);
      expect(s.side, FuelHomeSide.owner);
    });

    test('owner only: owner side, no switch, a driver pick is ignored', () {
      final s = FuelHomeState(
        cars: [aCar('c1')],
        pickedSide: FuelHomeSide.driver,
      );
      expect(s.showSideSwitch, isFalse);
      expect(s.side, FuelHomeSide.owner);
    });

    test(
      'driver only (a car or just an invitation): driver side, no switch',
      () {
        final withCar = FuelHomeState(drivingCars: [driven('x1')]);
        expect(withCar.hasOwnerSide, isFalse);
        expect(withCar.showSideSwitch, isFalse);
        expect(withCar.side, FuelHomeSide.driver);
        const invited = FuelHomeState(pendingInvitations: 1);
        expect(invited.side, FuelHomeSide.driver);
        expect(invited.showSideSwitch, isFalse);
      },
    );

    test('both: switch shown, owner first, then the pick', () {
      final s = FuelHomeState(cars: [aCar('c1')], drivingCars: [driven('x1')]);
      expect(s.showSideSwitch, isTrue);
      expect(s.side, FuelHomeSide.owner);
      expect(
        s.copyWith(pickedSide: FuelHomeSide.driver).side,
        FuelHomeSide.driver,
      );
    });

    test('selectSide shows the side and saves it on the phone', () async {
      final c = cubit();
      await c.load();
      c.selectSide(FuelHomeSide.driver);
      await Future<void>.delayed(Duration.zero);
      expect(c.state.pickedSide, FuelHomeSide.driver);
      expect(prefs.saved, FuelHomeSide.driver);
      await c.close();
    });

    test('load opens on the side saved last time', () async {
      prefs.saved = FuelHomeSide.driver;
      final c = cubit();
      await c.load();
      await Future<void>.delayed(Duration.zero);
      expect(c.state.pickedSide, FuelHomeSide.driver);
      await c.close();
    });
  });
}
