import 'dart:async';

import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/person.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/cars_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/car_detail_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import '../fake_drivers_repository.dart';
import '../fake_transactions_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_transaction.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/transaction_item.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class _Cars extends Mock implements CarsRepository {}

void main() {
  late _Cars cars;
  late StreamController<Car?> stream;
  late CarDetailCubit cubit;
  late FakeDriversRepository drivers;
  late FakeTransactionsRepository txs;
  late StreamController<List<Car>> ownedStream;

  Car car({
    bool tag = true,
    CarRelation relation = CarRelation.owner,
    OwnershipCategory? category = OwnershipCategory.private,
  }) => Car(
    id: 'c1',
    ownerId: 'o1',
    relation: relation,
    brand: 'Toyota',
    model: 'Camry',
    licensePlate: 'ABD1234',
    vehicleCategory: VehicleCategory.sedan,
    fuelType: FuelType.gasoline95,
    tankCapacityMl: 60000,
    hasTag: tag,
    ownershipCategory: category,
    updatedAt: DateTime.utc(2026, 5, 1),
  );

  setUpAll(() {
    registerFallbackValue(car());
    registerFallbackValue(OwnershipCategory.private);
  });

  setUp(() {
    cars = _Cars();
    stream = StreamController<Car?>.broadcast();
    when(() => cars.watchCar('c1')).thenAnswer((_) => stream.stream);
    when(() => cars.refreshCar('c1')).thenAnswer((_) async => right(car()));
    drivers = FakeDriversRepository();
    ownedStream = StreamController<List<Car>>.broadcast();
    when(() => cars.watchOwnedCars()).thenAnswer((_) => ownedStream.stream);
    txs = FakeTransactionsRepository();
    cubit = CarDetailCubit(cars, drivers, txs);
  });
  tearDown(() async {
    await cubit.close();
    await stream.close();
    await ownedStream.close();
    await drivers.close();
    await txs.close();
  });

  Future<void> pump() => Future<void>.delayed(Duration.zero);

  test('shows the cached car and asks the server for a fresh one', () async {
    await cubit.open('c1');
    stream.add(car());
    await pump();
    expect(cubit.state.car?.brand, 'Toyota');
    expect(cubit.state.loaded, isTrue);
    expect(cubit.state.isOwner, isTrue);
    verify(() => cars.refreshCar('c1')).called(1);
  });

  test('a car with no tag is reported through the entity', () async {
    await cubit.open('c1');
    stream.add(car(tag: false));
    await pump();
    expect(cubit.state.car!.hasTag, isFalse);
    expect(cubit.state.car!.canBeFueled, isFalse);
  });

  test('a driver sees the car but is not its owner', () async {
    await cubit.open('c1');
    stream.add(car(relation: CarRelation.driver));
    await pump();
    expect(cubit.state.isOwner, isFalse);
  });

  test('a failed refresh keeps the cached car, no error', () async {
    when(
      () => cars.refreshCar('c1'),
    ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
    await cubit.open('c1');
    stream.add(car());
    await pump();
    await cubit.refresh();
    expect(cubit.state.car, isNotNull);
    expect(cubit.state.error, isNull);
  });

  test('a failed refresh with nothing cached shows the error', () async {
    when(
      () => cars.refreshCar('c1'),
    ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.notFound)));
    await cubit.open('c1');
    expect(cubit.state.error, FuelErrorCode.notFound);
  });

  test('change category goes to the repository', () async {
    await cubit.open('c1');
    stream.add(car());
    await pump();
    when(
      () => cars.changeCategory(any(), OwnershipCategory.business),
    ).thenAnswer((_) async => right(car(category: OwnershipCategory.business)));
    await cubit.changeCategory(OwnershipCategory.business);
    verify(
      () => cars.changeCategory(any(), OwnershipCategory.business),
    ).called(1);
    expect(cubit.state.busy, isFalse);
  });

  test('the same category is not sent again', () async {
    await cubit.open('c1');
    stream.add(car());
    await pump();
    await cubit.changeCategory(OwnershipCategory.private);
    verifyNever(() => cars.changeCategory(any(), any()));
  });

  test('a failed category change shows the error', () async {
    await cubit.open('c1');
    stream.add(car());
    await pump();
    when(
      () => cars.changeCategory(any(), any()),
    ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
    await cubit.changeCategory(OwnershipCategory.family);
    expect(cubit.state.error, FuelErrorCode.offline);
  });

  test('delete (after the dialog) removes the car and reports it', () async {
    await cubit.open('c1');
    stream.add(car());
    await pump();
    when(() => cars.deleteCar('c1')).thenAnswer((_) async => right(unit));
    await cubit.delete();
    expect(cubit.state.deleted, isTrue);
    verify(() => cars.deleteCar('c1')).called(1);
  });

  test('delete while offline keeps the car and says so', () async {
    await cubit.open('c1');
    stream.add(car());
    await pump();
    when(
      () => cars.deleteCar('c1'),
    ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
    await cubit.delete();
    expect(cubit.state.deleted, isFalse);
    expect(cubit.state.error, FuelErrorCode.offline);
    expect(cubit.state.car, isNotNull);
  });

  test('delete during an open session says the car is busy', () async {
    await cubit.open('c1');
    stream.add(car());
    await pump();
    when(
      () => cars.deleteCar('c1'),
    ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.carBusy)));
    await cubit.delete();
    expect(cubit.state.error, FuelErrorCode.carBusy);
  });

  test('closing stops listening', () async {
    await cubit.open('c1');
    await cubit.close();
    expect(stream.hasListener, isFalse);
  });

  group('drivers (owner view)', () {
    Car withDrivers(List<String> ids) => car().copyWith(driverIds: ids);

    test(
      'drivers get their names, and open invitations are listed with a status',
      () async {
        await cubit.open('c1');
        stream.add(withDrivers(['d1', 'd2']));
        drivers.people.add({'d1': const Person(id: 'd1', name: 'Sara')});
        drivers.sent.add([
          invitation(
            id: 's1',
            direction: InvitationDirection.sent,
            driverId: 'd3',
            counterpart: const Person(id: 'd3', name: 'Omar'),
          ),
          invitation(
            id: 's2',
            direction: InvitationDirection.sent,
            driverId: 'd4',
            status: InvitationStatus.rejected,
          ),
          // Accepted: it shows as the driver, not as an invitation.
          invitation(
            id: 's3',
            direction: InvitationDirection.sent,
            driverId: 'd1',
            status: InvitationStatus.accepted,
          ),
          invitation(
            id: 's4',
            direction: InvitationDirection.sent,
            carId: 'other',
          ),
        ]);
        await pump();
        expect(cubit.state.drivers.map((d) => d.person.name), ['Sara', null]);
        expect(cubit.state.invitations.map((i) => i.id), ['s1', 's2']);
      },
    );

    test('a driver tile lists the categories of the cars they drive', () async {
      await cubit.open('c1');
      stream.add(withDrivers(['d1']));
      ownedStream.add([
        withDrivers(['d1']),
        Car(
          id: 'c2',
          ownerId: 'o1',
          relation: CarRelation.owner,
          brand: 'Kia',
          model: 'Rio',
          licensePlate: 'JKL1111',
          vehicleCategory: VehicleCategory.sedan,
          driverIds: const ['d1'],
          ownershipCategory: OwnershipCategory.business,
          updatedAt: DateTime.utc(2026, 5, 1),
        ),
      ]);
      await pump();
      expect(cubit.state.drivers.single.categories, [
        OwnershipCategory.private,
        OwnershipCategory.business,
      ]);
    });

    test(
      'removing a driver goes to the server and clears the busy flag',
      () async {
        await cubit.open('c1');
        stream.add(withDrivers(['d1']));
        await pump();
        await cubit.removeDriver('d1');
        expect(drivers.calls, contains('remove:c1:d1'));
        expect(cubit.state.removingId, isNull);
        expect(cubit.state.error, isNull);
      },
    );

    test('a failed removal shows the error', () async {
      await cubit.open('c1');
      stream.add(withDrivers(['d1']));
      await pump();
      drivers.failure = const FuelFailure(FuelErrorCode.offline);
      await cubit.removeDriver('d1');
      expect(cubit.state.error, FuelErrorCode.offline);
      expect(cubit.state.removingId, isNull);
    });

    test('a driver sees no drivers list', () async {
      await cubit.open('c1');
      stream.add(car(relation: CarRelation.driver).copyWith(driverIds: ['d1']));
      await pump();
      expect(cubit.state.drivers, isEmpty);
    });
  });

  group('recent transactions (FR-067)', () {
    test('asks for this car only and keeps the 3 newest', () async {
      await cubit.open('c1');
      expect(txs.filters.single, const TransactionFilter(carId: 'c1'));
      txs.history.add(
        TransactionHistory(
          totalCount: 4,
          items: [
            for (final n in [1, 2, 3, 4]) item(t: tx(id: 't$n')),
          ],
        ),
      );
      await pump();
      expect(
        [for (final i in cubit.state.recent) i.transaction.id],
        ['t1', 't2', 't3'],
      );
    });

    test('an owner refresh also refreshes the transactions', () async {
      await cubit.open('c1');
      stream.add(car());
      await pump();
      await cubit.refresh();
      expect(txs.calls, contains('refresh'));
    });

    test('a driver does not refresh the owner\'s transactions', () async {
      await cubit.open('c1');
      stream.add(car(relation: CarRelation.driver));
      await pump();
      txs.calls.clear();
      await cubit.refresh();
      expect(txs.calls, isEmpty);
    });
  });

  group('unpair tag (FR-069)', () {
    test('the owner unpairs after the dialog; the page is told once', () async {
      when(
        () => cars.unpairTag('c1'),
      ).thenAnswer((_) async => right(car(tag: false)));
      await cubit.open('c1');
      stream.add(car());
      await pump();
      await cubit.unpairTag();
      verify(() => cars.unpairTag('c1')).called(1);
      expect(cubit.state.unpaired, isTrue);
      expect(cubit.state.busy, isFalse);
    });

    test('offline keeps the tag and says so', () async {
      when(
        () => cars.unpairTag('c1'),
      ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
      await cubit.open('c1');
      stream.add(car());
      await pump();
      await cubit.unpairTag();
      expect(cubit.state.error, FuelErrorCode.offline);
      expect(cubit.state.unpaired, isFalse);
      expect(cubit.state.car?.hasTag, isTrue);
    });

    test('a driver, or a car with no tag, sends nothing', () async {
      await cubit.open('c1');
      stream.add(car(relation: CarRelation.driver));
      await pump();
      await cubit.unpairTag();
      stream.add(car(tag: false));
      await pump();
      await cubit.unpairTag();
      verifyNever(() => cars.unpairTag(any()));
    });
  });
}
