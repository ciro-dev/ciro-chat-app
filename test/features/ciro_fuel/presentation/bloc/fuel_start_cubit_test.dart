import 'dart:async';

import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_prices.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_session.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/cars_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/fuel_session_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/stations_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/services/car_tag_reader.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/services/current_position_reader.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_start_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class _Tags extends Mock implements CarTagReader {}

class _Position extends Mock implements CurrentPositionReader {}

class _Sessions extends Mock implements FuelSessionRepository {}

class _Stations extends Mock implements StationsRepository {}

class _Cars extends Mock implements CarsRepository {}

void main() {
  late _Tags tags;
  late _Position position;
  late _Sessions sessions;
  late _Stations stations;
  late _Cars cars;

  FuelSession session({bool covers = true, String driver = 'd1'}) =>
      FuelSession(
        id: 'v1',
        carId: 'c1',
        driverId: driver,
        stationId: 'st1',
        status: SessionStatus.tagScanned,
        ownerWalletCoversFullTank: covers,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );

  Car car({String owner = 'd1'}) => Car(
    id: 'c1',
    ownerId: owner,
    relation: owner == 'd1' ? CarRelation.owner : CarRelation.driver,
    brand: 'Toyota',
    model: 'Camry',
    licensePlate: 'ABC1',
    vehicleCategory: VehicleCategory.sedan,
    fuelType: FuelType.gasoline95,
    tankCapacityMl: 60000,
    hasTag: true,
    updatedAt: DateTime(2026),
  );

  StartedSession started({Car? c, bool covers = true, String driver = 'd1'}) =>
      StartedSession(
        session: session(covers: covers, driver: driver),
        car: c ?? car(),
      );

  FuelStartCubit cubit() =>
      FuelStartCubit(tags, position, sessions, stations, cars);

  setUp(() {
    tags = _Tags();
    position = _Position();
    sessions = _Sessions();
    stations = _Stations();
    cars = _Cars();
    when(() => cars.watchOwnedCars()).thenAnswer((_) => Stream.value(const []));
    when(
      () => cars.watchDrivingCars(),
    ).thenAnswer((_) => Stream.value(const []));
    when(
      () => tags.availability(),
    ).thenAnswer((_) async => TagAvailability.enabled);
    when(() => tags.stop()).thenAnswer((_) async {});
    when(
      () => position.currentPosition(),
    ).thenAnswer((_) async => const PositionGranted(24.7, 46.7, 4));
    when(
      () => sessions.start(
        tagId: any(named: 'tagId'),
        lat: any(named: 'lat'),
        lng: any(named: 'lng'),
      ),
    ).thenAnswer((_) async => right(started()));
    when(() => stations.refreshPrices()).thenAnswer(
      (_) async => right(
        FuelPrices(
          priceMilli: const {FuelType.gasoline95: 2330},
          updatedAt: DateTime(2026),
        ),
      ),
    );
  });

  group('availability decides which actions show', () {
    for (final a in TagAvailability.values) {
      test('$a', () async {
        when(() => tags.availability()).thenAnswer((_) async => a);
        final c = cubit();
        await c.init();
        expect(c.state, StartReady(a));
        await c.close();
      });
    }
  });

  group('location', () {
    final cases = {
      const PositionDenied(): LocationProblem.denied,
      const PositionDeniedForever(): LocationProblem.deniedForever,
      const PositionServiceOff(): LocationProblem.serviceOff,
      const PositionTimeout(): LocationProblem.timeout,
    };
    for (final e in cases.entries) {
      test('${e.value} → an explanation state and no API call', () async {
        when(() => position.currentPosition()).thenAnswer((_) async => e.key);
        when(() => tags.readTagId()).thenAnswer((_) async => '04A23B1C');
        final c = cubit();
        await c.init();
        await c.startWithTag();
        expect(c.state, StartLocationProblem(e.value));
        verifyNever(
          () => sessions.start(
            tagId: any(named: 'tagId'),
            lat: any(named: 'lat'),
            lng: any(named: 'lng'),
          ),
        );
        await c.close();
      });
    }
  });

  test('a tap → started', () async {
    when(() => tags.readTagId()).thenAnswer((_) async => '04A23B1C');
    final c = cubit();
    await c.init();
    final seen = <Type>[];
    c.stream.listen((s) => seen.add(s.runtimeType));
    await c.startWithTag();
    await pumpEventQueue();
    expect(seen, [StartReadingTag, StartLocating, StartStarting, StartStarted]);
    verify(
      () => sessions.start(tagId: '04A23B1C', lat: 24.7, lng: 46.7),
    ).called(1);
    await c.close();
  });

  group('each FR-013 code has its own error state', () {
    for (final code in [
      FuelErrorCode.tagNotLinked,
      FuelErrorCode.notAtStation,
      FuelErrorCode.stationInactive,
      FuelErrorCode.notDriverOfCar,
      FuelErrorCode.carIncomplete,
      FuelErrorCode.carBusy,
      FuelErrorCode.offline,
    ]) {
      test('$code', () async {
        when(() => tags.readTagId()).thenAnswer((_) async => '04A23B1C');
        when(
          () => sessions.start(
            tagId: any(named: 'tagId'),
            lat: any(named: 'lat'),
            lng: any(named: 'lng'),
          ),
        ).thenAnswer((_) async => left(FuelFailure(code)));
        final c = cubit();
        await c.init();
        await c.startWithTag();
        expect(c.state, StartError(code));
        await c.close();
      });
    }
  });

  group('coming back to the app (iPhone NFC sheet, Settings)', () {
    test('after the tap opened the session, the session stays', () async {
      when(() => tags.readTagId()).thenAnswer((_) async => '04A23B1C');
      final c = cubit();
      await c.init();
      await c.startWithTag();
      expect(c.state, isA<StartStarted>());
      // The NFC sheet closes after the session opened: the app resumes.
      await c.recheck();
      expect(c.state, isA<StartStarted>());
      verify(() => tags.availability()).called(1);
      await c.close();
    });

    test(
      'a recheck still running when the tap starts never resets it',
      () async {
        when(() => tags.readTagId()).thenAnswer((_) async => '04A23B1C');
        final c = cubit();
        await c.init();
        final pending = Completer<TagAvailability>();
        when(() => tags.availability()).thenAnswer((_) => pending.future);
        final recheck = c.recheck();
        await c.startWithTag();
        pending.complete(TagAvailability.enabled);
        await recheck;
        expect(c.state, isA<StartStarted>());
        await c.close();
      },
    );

    test('an error stays on screen', () async {
      when(() => tags.readTagId()).thenAnswer((_) async => '04A23B1C');
      when(
        () => sessions.start(
          tagId: any(named: 'tagId'),
          lat: any(named: 'lat'),
          lng: any(named: 'lng'),
        ),
      ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.carBusy)));
      final c = cubit();
      await c.init();
      await c.startWithTag();
      await c.recheck();
      expect(c.state, const StartError(FuelErrorCode.carBusy));
      await c.close();
    });

    test('on the start choices, NFC is checked again', () async {
      final c = cubit();
      await c.init();
      when(
        () => tags.availability(),
      ).thenAnswer((_) async => TagAvailability.disabled);
      await c.recheck();
      expect(c.state, const StartReady(TagAvailability.disabled));
      await c.close();
    });

    test('after a location problem, coming back shows the choices', () async {
      when(() => tags.readTagId()).thenAnswer((_) async => '04A23B1C');
      when(
        () => position.currentPosition(),
      ).thenAnswer((_) async => const PositionServiceOff());
      final c = cubit();
      await c.init();
      await c.startWithTag();
      expect(c.state, const StartLocationProblem(LocationProblem.serviceOff));
      await c.recheck();
      expect(c.state, const StartReady(TagAvailability.enabled));
      await c.close();
    });
  });

  test('an NFC cancel goes back to ready with no error', () async {
    when(() => tags.readTagId()).thenAnswer((_) async => null);
    final c = cubit();
    await c.init();
    await c.startWithTag();
    expect(c.state, const StartReady(TagAvailability.enabled));
    verifyNever(() => position.currentPosition());
    await c.close();
  });

  group('QR', () {
    test('an invalid payload → qrNotCiro and nothing is sent', () async {
      final c = cubit();
      await c.init();
      await c.startWithQr('https://example.com');
      expect(c.state, const StartQrNotCiro());
      verifyNever(() => position.currentPosition());
      verifyNever(
        () => sessions.start(
          tagId: any(named: 'tagId'),
          lat: any(named: 'lat'),
          lng: any(named: 'lng'),
        ),
      );
      await c.close();
    });

    test(
      'a valid payload makes the same start call with the upper-cased id',
      () async {
        final c = cubit();
        await c.init();
        await c.startWithQr('ciro-fuel:car:04a23b1c');
        expect(c.state, isA<StartStarted>());
        verify(
          () => sessions.start(tagId: '04A23B1C', lat: 24.7, lng: 46.7),
        ).called(1);
        await c.close();
      },
    );
  });

  group('low balance hint', () {
    // 60 L × 2.33 = 139.80 SAR = 13,980 halalas.
    Future<StartStarted> run({int? balance, StartedSession? s}) async {
      when(() => tags.readTagId()).thenAnswer((_) async => '04A23B1C');
      when(
        () => sessions.start(
          tagId: any(named: 'tagId'),
          lat: any(named: 'lat'),
          lng: any(named: 'lng'),
        ),
      ).thenAnswer((_) async => right(s ?? started()));
      final c = cubit()..setOwnerBalance(balance);
      await c.init();
      await c.startWithTag();
      final st = c.state as StartStarted;
      await c.close();
      return st;
    }

    test(
      'the owner\'s own car below a full tank → the hint, with the balance',
      () async {
        final s = await run(balance: 5000);
        expect(s.hint, const LowBalanceHint(balanceHalalas: 5000));
      },
    );

    test('the owner\'s own car with enough balance → no hint', () async {
      expect((await run(balance: 13980)).hint, isNull);
    });

    test('no balance given → no hint', () async {
      expect((await run()).hint, isNull);
    });

    test('a driver who does not own the car → no hint until B-15', () async {
      final s = await run(
        balance: 1,
        s: started(c: car(owner: 'o9')),
      );
      expect(s.hint, isNull);
    });

    test(
      'with B-15 the server flag drives the driver hint, with no balance',
      () async {
        final s = await run(
          s: started(c: car(owner: 'o9'), covers: false),
        );
        expect(s.hint, const LowBalanceHint());
      },
    );
  });

  test('close() stops NFC', () async {
    final c = cubit();
    await c.close();
    verify(() => tags.stop()).called(1);
  });

  group('the assigned car (PU-013, R42)', () {
    Car fuelable(
      String id, {
      CarRelation relation = CarRelation.owner,
      bool active = true,
      bool tag = true,
    }) => Car(
      id: id,
      ownerId: 'd1',
      relation: relation,
      brand: 'Toyota',
      model: 'Camry',
      licensePlate: 'ABC1',
      vehicleCategory: VehicleCategory.sedan,
      isActive: active,
      hasTag: tag,
      updatedAt: DateTime(2026),
    );

    Future<Car?> assigned(List<Car> owned, List<Car> driven) async {
      when(() => cars.watchOwnedCars()).thenAnswer((_) => Stream.value(owned));
      when(
        () => cars.watchDrivingCars(),
      ).thenAnswer((_) => Stream.value(driven));
      final c = cubit();
      await c.init();
      final s = c.state as StartReady;
      await c.close();
      return s.assignedCar;
    }

    test(
      'exactly one active car with a tag, owned or driven → that car',
      () async {
        expect((await assigned([fuelable('a')], const []))?.id, 'a');
        expect(
          (await assigned(const [], [
            fuelable('b', relation: CarRelation.driver),
          ]))?.id,
          'b',
        );
        // An inactive car and a car with no tag don't count.
        expect(
          (await assigned([
            fuelable('a'),
            fuelable('x', active: false),
            fuelable('y', tag: false),
          ], const []))?.id,
          'a',
        );
      },
    );

    test('the same car in both lists counts once', () async {
      expect((await assigned([fuelable('a')], [fuelable('a')]))?.id, 'a');
    });

    test('none or two → no assigned car', () async {
      expect(await assigned(const [], const []), isNull);
      expect(await assigned([fuelable('a')], [fuelable('b')]), isNull);
    });

    test(
      'a cache that never answers → no assigned car, start still works',
      () async {
        when(
          () => cars.watchOwnedCars(),
        ).thenAnswer((_) => const Stream.empty());
        final c = cubit();
        await c.init();
        expect(c.state, const StartReady(TagAvailability.enabled));
        await c.close();
      },
    );

    test('the assigned car stays after a cancelled tap', () async {
      when(
        () => cars.watchOwnedCars(),
      ).thenAnswer((_) => Stream.value([fuelable('a')]));
      when(() => tags.readTagId()).thenAnswer((_) async => null);
      final c = cubit();
      await c.init();
      await c.startWithTag();
      expect((c.state as StartReady).assignedCar?.id, 'a');
      await c.close();
    });
  });
}
