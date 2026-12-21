import 'package:ciro_chat_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/repositories/cars_repository_impl.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car_draft.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'repo_test_harness.dart';

class _MockAuth extends Mock implements AuthLocalDataSource {}

/// `/cars/me`, `/cars/me/driving` and `/car-ownerships/me` (API.md §5, §6).
void main() {
  late RepoHarness h;
  late CarsRepositoryImpl repo;
  late _MockAuth auth;

  setUp(() async {
    h = await RepoHarness.create();
    auth = _MockAuth();
    when(() => auth.getUserId()).thenAnswer((_) async => 'o1');
    repo = CarsRepositoryImpl(h.cars, h.local, auth);
  });
  tearDown(() => h.dispose());

  FuelFailure failureOf(dynamic either) =>
      either.match((f) => f, (_) => throw StateError('expected a failure'))
          as FuelFailure;

  Car carOf(dynamic either) =>
      either.match((f) => throw StateError('failed: ${f.code}'), (c) => c)
          as Car;

  Map<String, dynamic> car({String id = 'c1', String plate = 'ABD1234'}) => {
    ...carJson(id: id, ownerId: 'o1'),
    'licensePlate': plate,
  };

  Map<String, dynamic> record(
    String id,
    String carId,
    String category, [
    String at = '2026-05-01T08:00:00.000Z',
  ]) => {
    'id': id,
    'ownerId': 'o1',
    'carId': carId,
    'category': category,
    'createdAt': at,
    'updatedAt': at,
  };

  CarDraft draft({
    OwnershipCategory category = OwnershipCategory.family,
    String plate = 'abd 1234',
  }) => CarDraft(
    brand: 'Toyota',
    model: 'Camry',
    plateInput: plate,
    vehicleCategory: VehicleCategory.sedan,
    fuelType: FuelType.gasoline95,
    tankCapacityInput: '60',
    lifetimeKmInput: '1000',
    ownershipCategory: category,
  );

  void ownerships(List<Object?> records) =>
      h.adapter.on('GET /car-ownerships/me', page(records));

  test('owner cars flow network → fuel_cars → stream', () async {
    h.adapter.on('GET /cars/me', page([car()]));
    ownerships([record('r1', 'c1', 'private')]);
    final seen = <int>[];
    final sub = repo.watchOwnedCars().listen((l) => seen.add(l.length));
    await until(() => seen.isNotEmpty);
    expect(seen.last, 0);
    await repo.refreshOwnedCars();
    await until(() => seen.last == 1);
    expect(seen.last, 1);
    expect(await repo.lastSyncedAt(), isNotNull);
    await sub.cancel();
  });

  test('offline serves the cache with lastSyncedAt', () async {
    h.adapter.on('GET /cars/me', page([car()]));
    ownerships([record('r1', 'c1', 'private')]);
    await repo.refreshOwnedCars();
    h.adapter.on('GET /cars/me', Reply.offline());
    final result = await repo.refreshOwnedCars();
    expect(failureOf(result).code, FuelErrorCode.offline);
    final cached = await repo.watchOwnedCars().first;
    expect(cached.single.id, 'c1');
    expect(await repo.lastSyncedAt(), isNotNull);
  });

  test('a refresh removes cars the server no longer has', () async {
    h.adapter.on(
      'GET /cars/me',
      page([car(), car(id: 'c2', plate: 'ABD5555')]),
    );
    ownerships(const []);
    await repo.refreshOwnedCars();
    h.adapter.on('GET /cars/me', page([car()]));
    await repo.refreshOwnedCars();
    expect((await repo.watchOwnedCars().first).map((c) => c.id), ['c1']);
  });

  test('the owned list follows nextCursor to the last page', () async {
    h.adapter.routes['GET /cars/me'] = (o) =>
        o.queryParameters['cursor'] == 'p2'
        ? page([car(id: 'c2', plate: 'ABD5555')])
        : page([car()], 'p2');
    ownerships(const []);
    final cars = (await repo.refreshOwnedCars()).getOrElse((_) => []);
    expect(cars.map((c) => c.id), ['c1', 'c2']);
  });

  test('a car I drive is never "No tag": it comes without nfcId', () async {
    final restricted = {...carJson(ownerId: 'someone')}..remove('nfcId');
    h.adapter.on('GET /cars/me/driving', page([restricted]));
    final cars = (await repo.refreshDrivingCars()).getOrElse((_) => []);
    expect(cars.single.relation, CarRelation.driver);
    expect(cars.single.hasTag, isTrue);
  });

  group('category (API.md §6)', () {
    test('comes from my car-ownerships; the newest record wins', () async {
      h.adapter.on('GET /cars/me', page([car()]));
      ownerships([
        record('r1', 'c1', 'private', '2026-05-01T08:00:00.000Z'),
        record('r2', 'c1', 'business', '2026-05-02T08:00:00.000Z'),
      ]);
      final cars = (await repo.refreshOwnedCars()).getOrElse((_) => []);
      expect(cars.single.ownershipCategory, OwnershipCategory.business);
      expect(cars.single.ownershipRecordId, 'r2');
    });

    test('a failing car-ownerships list keeps the cached category', () async {
      h.adapter.on('GET /cars/me', page([car()]));
      ownerships([record('r1', 'c1', 'family')]);
      await repo.refreshOwnedCars();
      h.adapter.on('GET /car-ownerships/me', Reply.error(500, 'boom'));
      final cars = (await repo.refreshOwnedCars()).getOrElse((_) => []);
      expect(cars.single.ownershipCategory, OwnershipCategory.family);
      expect(cars.single.ownershipRecordId, 'r1');
    });

    test('changing it patches my record of the car', () async {
      h.adapter.on('GET /cars/me', page([car()]));
      ownerships([record('r1', 'c1', 'private')]);
      final cars = (await repo.refreshOwnedCars()).getOrElse((_) => []);
      Object? body;
      h.adapter.routes['PATCH /car-ownerships/r1'] = (o) {
        body = o.data;
        return Reply.ok(record('r1', 'c1', 'family'));
      };
      final changed = carOf(
        await repo.changeCategory(cars.single, OwnershipCategory.family),
      );
      expect(changed.ownershipCategory, OwnershipCategory.family);
      expect(body, {'category': 'family'});
      expect(h.adapter.calls, isNot(contains('PUT /cars/c1')));
    });

    test('a car with no known record looks it up first', () async {
      h.adapter.on('GET /cars/me', page([car()]));
      h.adapter.on('GET /car-ownerships/me', Reply.error(500, 'boom'));
      final cars = (await repo.refreshOwnedCars()).getOrElse((_) => []);
      expect(cars.single.ownershipRecordId, isNull);
      ownerships([record('r9', 'c1', 'private')]);
      h.adapter.on(
        'PATCH /car-ownerships/r9',
        Reply.ok(record('r9', 'c1', 'business')),
      );
      final changed = carOf(
        await repo.changeCategory(cars.single, OwnershipCategory.business),
      );
      expect(changed.ownershipRecordId, 'r9');
      expect(changed.ownershipCategory, OwnershipCategory.business);
    });
  });

  group('writes', () {
    test('the create body is the car fields only (API.md §5)', () async {
      Object? sent;
      h.adapter.routes['POST /cars'] = (o) {
        sent = o.data;
        return Reply.ok(car());
      };
      ownerships([record('r1', 'c1', 'private')]);
      await repo.addCar(draft(category: OwnershipCategory.private));
      expect(sent, {
        'brand': 'Toyota',
        'model': 'Camry',
        'licensePlate': 'ABD1234',
        'vehicleCategory': 'sedan',
        'fuelType': 'gasoline_95',
        'lifeTimeKilometers': 1000,
        'tankCapacity': 60.0,
      });
    });

    test('create, then another category on the new record', () async {
      h.adapter.on('POST /cars', Reply.ok(car()));
      ownerships([record('r1', 'c1', 'private')]);
      h.adapter.on(
        'PATCH /car-ownerships/r1',
        Reply.ok(record('r1', 'c1', 'family')),
      );
      final created = carOf(await repo.addCar(draft()));
      expect(created.id, 'c1');
      expect(created.ownershipCategory, OwnershipCategory.family);
      expect(created.ownershipRecordId, 'r1');
      expect(h.adapter.calls, [
        'POST /cars',
        'GET /car-ownerships/me',
        'PATCH /car-ownerships/r1',
      ]);
      expect((await repo.watchOwnedCars().first).single.id, 'c1');
    });

    test('private needs no patch', () async {
      h.adapter.on('POST /cars', Reply.ok(car()));
      ownerships([record('r1', 'c1', 'private')]);
      final created = carOf(
        await repo.addCar(draft(category: OwnershipCategory.private)),
      );
      expect(created.ownershipCategory, OwnershipCategory.private);
      expect(h.adapter.calls, isNot(contains('PATCH /car-ownerships/r1')));
    });

    test('a failed category patch still gives the new car, private', () async {
      h.adapter.on('POST /cars', Reply.ok(car()));
      ownerships([record('r1', 'c1', 'private')]);
      h.adapter.on('PATCH /car-ownerships/r1', Reply.error(500, 'boom'));
      final created = carOf(await repo.addCar(draft()));
      expect(created.ownershipCategory, OwnershipCategory.private);
    });

    test('update sends the car fields only', () async {
      Map<String, dynamic>? sent;
      h.adapter.routes['PUT /cars/c1'] = (o) {
        sent = Map<String, dynamic>.from(o.data as Map);
        return Reply.ok(car());
      };
      final result = await repo.updateCar('c1', draft());
      expect(result.isRight(), isTrue);
      expect(sent!.keys, isNot(contains('owner')));
      expect(sent!.keys, isNot(contains('image')));
      expect(sent!.keys, isNot(contains('ownershipCategory')));
      expect(h.adapter.calls, ['PUT /cars/c1']);
    });

    test('an invalid plate is invalid input, nothing is sent', () async {
      final result = await repo.addCar(draft(plate: 'ab'));
      expect(failureOf(result).code, FuelErrorCode.invalidInput);
      expect(h.adapter.calls, isEmpty);
    });

    test('delete removes the cached car', () async {
      h.adapter.on('GET /cars/me', page([car()]));
      ownerships(const []);
      await repo.refreshOwnedCars();
      h.adapter.on('DELETE /cars/c1', Reply.ok(car()));
      expect((await repo.deleteCar('c1')).isRight(), isTrue);
      expect(await repo.watchOwnedCars().first, isEmpty);
    });

    test('every write is offline when the phone is', () async {
      h.adapter.on('POST /cars', Reply.offline());
      h.adapter.on('PUT /cars/c1', Reply.offline());
      h.adapter.on('DELETE /cars/c1', Reply.offline());
      expect(failureOf(await repo.addCar(draft())).code, FuelErrorCode.offline);
      expect(
        failureOf(await repo.updateCar('c1', draft())).code,
        FuelErrorCode.offline,
      );
      expect(failureOf(await repo.deleteCar('c1')).code, FuelErrorCode.offline);
    });
  });

  group('errors', () {
    test('403 → forbidden', () async {
      h.adapter.on(
        'PUT /cars/c1',
        Reply.error(403, 'Only the main owner can change this car'),
      );
      expect(
        failureOf(await repo.updateCar('c1', draft())).code,
        FuelErrorCode.forbidden,
      );
    });

    test('404 → notFound', () async {
      h.adapter.on('PUT /cars/c1', Reply.error(404, 'Car not found'));
      expect(
        failureOf(await repo.updateCar('c1', draft())).code,
        FuelErrorCode.notFound,
      );
    });

    test('409 plate taken → plateTaken', () async {
      h.adapter.on(
        'POST /cars',
        Reply.error(409, 'A car with this license plate already exists'),
      );
      expect(
        failureOf(await repo.addCar(draft())).code,
        FuelErrorCode.plateTaken,
      );
    });

    test('a 500 → unknown', () async {
      h.adapter.on('POST /cars', Reply.error(500, 'Internal server error'));
      expect(failureOf(await repo.addCar(draft())).code, FuelErrorCode.unknown);
    });
  });

  test('refreshCar decides owner or driver from the owner id', () async {
    h.adapter.on('GET /cars/c1', Reply.ok(carJson(ownerId: 'o1')));
    expect(carOf(await repo.refreshCar('c1')).relation, CarRelation.owner);
    h.adapter.on('GET /cars/c1', Reply.ok(carJson(ownerId: 'someone')));
    expect(carOf(await repo.refreshCar('c1')).relation, CarRelation.driver);
  });

  test('refreshCar keeps the cached category', () async {
    h.adapter.on('GET /cars/me', page([car()]));
    ownerships([record('r1', 'c1', 'business')]);
    await repo.refreshOwnedCars();
    h.adapter.on('GET /cars/c1', Reply.ok(car()));
    expect(
      carOf(await repo.refreshCar('c1')).ownershipCategory,
      OwnershipCategory.business,
    );
  });

  group('tag (FR-069, B-26)', () {
    test('a scanned tag is sent as nfcId on create', () async {
      Object? sent;
      h.adapter.routes['POST /cars'] = (o) {
        sent = o.data;
        return Reply.ok(car());
      };
      ownerships([record('r1', 'c1', 'private')]);
      await repo.addCar(
        CarDraft(
          brand: 'Toyota',
          model: 'Camry',
          plateInput: 'abd 1234',
          vehicleCategory: VehicleCategory.sedan,
          fuelType: FuelType.gasoline95,
          tankCapacityInput: '60',
          lifetimeKmInput: '1000',
          tagId: '04A2B3C4D5E6F7',
        ),
      );
      expect((sent! as Map)['nfcId'], '04A2B3C4D5E6F7');
    });

    test(
      'no scanned tag sends no nfcId, so an edit keeps the paired one',
      () async {
        Object? sent;
        h.adapter.routes['PUT /cars/c1'] = (o) {
          sent = o.data;
          return Reply.ok(car());
        };
        await repo.updateCar('c1', draft());
        expect((sent! as Map).containsKey('nfcId'), isFalse);
      },
    );

    test('the owner keeps the last 4 characters of the tag, cached', () async {
      h.adapter.on('GET /cars/c1', Reply.ok(car()));
      // carJson's tag is 04A23B1C.
      final mine = carOf(await repo.refreshCar('c1'));
      expect(mine.tagSuffix, '3B1C');
      final cached = await repo.watchCar('c1').first;
      expect(cached?.tagSuffix, '3B1C');
    });

    test('a car I drive never keeps any part of a tag', () async {
      // Even if a server sent nfcId to a driver by mistake (G-38).
      h.adapter.on('GET /cars/c1', Reply.ok(carJson(ownerId: 'someone')));
      final driven = carOf(await repo.refreshCar('c1'));
      expect(driven.relation, CarRelation.driver);
      expect(driven.tagSuffix, isNull);
      final cached = await repo.watchCar('c1').first;
      expect(cached?.tagSuffix, isNull);
    });

    test(
      'unpair calls DELETE /cars/:id/tag and caches the car without a tag',
      () async {
        h.adapter.on('GET /cars/c1', Reply.ok(car()));
        await repo.refreshCar('c1');
        h.adapter.on(
          'DELETE /cars/c1/tag',
          Reply.ok({...car(), 'nfcId': null}),
        );
        final after = carOf(await repo.unpairTag('c1'));
        expect(after.hasTag, isFalse);
        expect(after.tagSuffix, isNull);
        final cached = await repo.watchCar('c1').first;
        expect(cached?.hasTag, isFalse);
      },
    );

    test(
      '409 FUEL_DEVICE_TAKEN → tagTaken; the message alone works too',
      () async {
        h.adapter.on(
          'POST /cars',
          Reply.error(
            409,
            'This NFC tag is already assigned to a car',
            code: 'FUEL_DEVICE_TAKEN',
          ),
        );
        expect(
          failureOf(await repo.addCar(draft())).code,
          FuelErrorCode.tagTaken,
        );
        h.adapter.on(
          'POST /cars',
          Reply.error(409, 'This NFC tag is already assigned to a car'),
        );
        expect(
          failureOf(await repo.addCar(draft())).code,
          FuelErrorCode.tagTaken,
        );
      },
    );

    test('unpair offline keeps the tag', () async {
      h.adapter.on('GET /cars/c1', Reply.ok(car()));
      await repo.refreshCar('c1');
      h.adapter.on('DELETE /cars/c1/tag', Reply.offline());
      expect(failureOf(await repo.unpairTag('c1')).code, FuelErrorCode.offline);
      expect((await repo.watchCar('c1').first)?.hasTag, isTrue);
    });

    test(
      'a co-owner or driver gets 403 FUEL_NOT_CAR_OWNER → forbidden',
      () async {
        h.adapter.on(
          'DELETE /cars/c1/tag',
          Reply.error(
            403,
            'Only the main owner can change this car',
            code: 'FUEL_NOT_CAR_OWNER',
          ),
        );
        expect(
          failureOf(await repo.unpairTag('c1')).code,
          FuelErrorCode.forbidden,
        );
      },
    );
  });
}
