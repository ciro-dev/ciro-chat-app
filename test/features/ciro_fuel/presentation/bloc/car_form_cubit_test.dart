import 'dart:async';

import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car_draft.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/cars_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/services/car_tag_reader.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/car_form_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class _Cars extends Mock implements CarsRepository {}

class _Tags extends Mock implements CarTagReader {}

class _FakeDraft extends Fake implements CarDraft {}

void main() {
  late _Cars cars;
  late _Tags tags;
  late CarFormCubit cubit;

  final saved = Car(
    id: 'c1',
    ownerId: 'o1',
    relation: CarRelation.owner,
    brand: 'Toyota',
    model: 'Camry',
    licensePlate: 'ABD1234',
    vehicleCategory: VehicleCategory.sedan,
    fuelType: FuelType.gasoline95,
    tankCapacityMl: 60500,
    lifetimeKm: 1000,
    imageUrl: '/uploads/a.jpg',
    ownershipCategory: OwnershipCategory.family,
    updatedAt: DateTime.utc(2026, 5, 1),
  );

  setUpAll(() {
    registerFallbackValue(_FakeDraft());
  });

  setUp(() {
    cars = _Cars();
    tags = _Tags();
    when(
      () => tags.availability(),
    ).thenAnswer((_) async => TagAvailability.enabled);
    when(() => tags.stop()).thenAnswer((_) async {});
    cubit = CarFormCubit(cars, tags);
  });
  tearDown(() => cubit.close());

  void fillValid() {
    cubit
      ..setBrand('Toyota')
      ..setModel('Camry')
      ..setPlate('abd 1234')
      ..setVehicleCategory(VehicleCategory.sedan)
      ..setFuelType(FuelType.gasoline95)
      ..setTank('60.5')
      ..setKm('1000');
  }

  test('nothing is valid at first and no error shows before typing', () {
    expect(cubit.state.canSave, isFalse);
    for (final f in CarFormField.values) {
      expect(cubit.state.errorFor(f), isNull);
    }
  });

  test('per-field errors show only after the field is touched', () {
    cubit.setBrand('');
    cubit.setPlate('ABC1234');
    cubit.setTank('0');
    cubit.setKm('12.5');
    expect(cubit.state.errorFor(CarFormField.brand), 'required');
    expect(cubit.state.errorFor(CarFormField.model), isNull);
    expect(cubit.state.errorFor(CarFormField.plate), 'invalid');
    expect(cubit.state.errorFor(CarFormField.tank), 'tank_range');
    expect(cubit.state.errorFor(CarFormField.km), 'km_invalid');
    cubit.setPlate('ABد1234');
    expect(cubit.state.errorFor(CarFormField.plate), 'mixedScripts');
  });

  // No photo: the server picks the image from brand and model (API.md §5).
  test('Save needs every field, and no photo', () async {
    fillValid();
    expect(cubit.state.canSave, isTrue);
    cubit.setTank('301');
    expect(cubit.state.canSave, isFalse);
    cubit.setTank('60.1234');
    expect(cubit.state.canSave, isFalse);
    cubit.setTank('60');
    cubit.setKm('');
    expect(cubit.state.canSave, isFalse);
  });

  test('save sends the draft, then reports the saved car', () async {
    fillValid();
    when(() => cars.addCar(any())).thenAnswer((_) async => right(saved));
    await cubit.save();
    expect(cubit.state.saved, saved);
    expect(cubit.state.sending, isFalse);
    expect(
      cubit.state.canSave,
      isFalse,
      reason: 'a saved form cannot be sent again',
    );
    final sent =
        verify(() => cars.addCar(captureAny())).captured.single as CarDraft;
    expect(sent.plateInput, 'abd 1234');
  });

  test('save does nothing while the form is invalid', () async {
    await cubit.save();
    verifyNever(() => cars.addCar(any()));
  });

  test('a duplicate plate keeps the input and shows the error', () async {
    fillValid();
    when(() => cars.addCar(any())).thenAnswer(
      (_) async => left(const FuelFailure(FuelErrorCode.plateTaken)),
    );
    await cubit.save();
    expect(cubit.state.error, FuelErrorCode.plateTaken);
    expect(cubit.state.draft.plateInput, 'abd 1234');
    expect(cubit.state.saved, isNull);
    expect(
      cubit.state.canSave,
      isTrue,
      reason: 'the user can fix the plate and retry',
    );
    cubit.setPlate('abd 1235');
    expect(cubit.state.error, isNull, reason: 'editing clears the old error');
  });

  test('offline shows the offline message and keeps everything', () async {
    fillValid();
    when(
      () => cars.addCar(any()),
    ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
    await cubit.save();
    expect(cubit.state.error, FuelErrorCode.offline);
    expect(cubit.state.draft.brand, 'Toyota');
  });

  test('a second tap while sending is ignored', () async {
    fillValid();
    when(() => cars.addCar(any())).thenAnswer((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      return right(saved);
    });
    final first = cubit.save();
    await cubit.save();
    await first;
    verify(() => cars.addCar(any())).called(1);
  });

  group('edit', () {
    test('pre-fills the form from the car', () {
      cubit.startEdit(saved);
      final d = cubit.state.draft;
      expect(d.brand, 'Toyota');
      expect(d.plateInput, 'ABD1234');
      expect(d.tankCapacityInput, '60.5');
      expect(d.lifetimeKmInput, '1000');
      expect(d.ownershipCategory, OwnershipCategory.family);
      expect(cubit.state.isEdit, isTrue);
      expect(cubit.state.canSave, isTrue);
    });

    test('a whole tank has no decimals', () {
      cubit.startEdit(
        Car(
          id: 'c',
          ownerId: 'o',
          relation: CarRelation.owner,
          brand: 'a',
          model: 'b',
          licensePlate: 'ABD1',
          vehicleCategory: VehicleCategory.suv,
          tankCapacityMl: 60000,
          imageUrl: '/x.jpg',
          updatedAt: DateTime.utc(2026),
          fuelType: FuelType.diesel,
        ),
      );
      expect(cubit.state.draft.tankCapacityInput, '60');
    });

    test('save calls update with the car id', () async {
      cubit.startEdit(saved);
      when(
        () => cars.updateCar('c1', any()),
      ).thenAnswer((_) async => right(saved));
      await cubit.save();
      verify(() => cars.updateCar('c1', any())).called(1);
      verifyNever(() => cars.addCar(any()));
    });
  });

  group('car tag (FR-069)', () {
    const uid = '04A2B3C4D5E6F7';

    test(
      'the row stays hidden until NFC is checked, and on a phone without NFC',
      () async {
        expect(cubit.state.showTag, isFalse);
        when(
          () => tags.availability(),
        ).thenAnswer((_) async => TagAvailability.unsupported);
        await cubit.checkTagAvailability();
        expect(cubit.state.tagStep, CarTagStep.unavailable);
        expect(cubit.state.showTag, isFalse);
      },
    );

    test('NFC off shows the row as off; enabled is ready to scan', () async {
      when(
        () => tags.availability(),
      ).thenAnswer((_) async => TagAvailability.disabled);
      await cubit.checkTagAvailability();
      expect(cubit.state.tagStep, CarTagStep.off);
      expect(cubit.state.showTag, isTrue);
      when(
        () => tags.availability(),
      ).thenAnswer((_) async => TagAvailability.enabled);
      await cubit.checkTagAvailability();
      expect(cubit.state.tagStep, CarTagStep.idle);
    });

    test(
      'a scan keeps the UID in the draft and shows only its last 4 characters',
      () async {
        when(() => tags.readTagId()).thenAnswer((_) async => uid);
        await cubit.scanTag();
        expect(cubit.state.draft.tagId, uid);
        expect(cubit.state.tagSuffixShown, 'E6F7');
        expect(cubit.state.tagStep, CarTagStep.idle);
      },
    );

    test('scanning blocks Save until the read ends', () async {
      fillValid();
      final read = Completer<String?>();
      when(() => tags.readTagId()).thenAnswer((_) => read.future);
      final scan = cubit.scanTag();
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.tagStep, CarTagStep.scanning);
      expect(cubit.state.canSave, isFalse);
      read.complete(uid);
      await scan;
      expect(cubit.state.canSave, isTrue);
    });

    test(
      'no tag read says so; a cancel goes back to ready without a message',
      () async {
        when(() => tags.readTagId()).thenAnswer((_) async => null);
        await cubit.scanTag();
        expect(cubit.state.tagStep, CarTagStep.notRead);
        expect(cubit.state.draft.tagId, isNull);

        final read = Completer<String?>();
        when(() => tags.readTagId()).thenAnswer((_) => read.future);
        when(() => tags.stop()).thenAnswer((_) async {
          if (!read.isCompleted) read.complete(null);
        });
        final scan = cubit.scanTag();
        await Future<void>.delayed(Duration.zero);
        await cubit.cancelScan();
        await scan;
        expect(cubit.state.tagStep, CarTagStep.idle);
      },
    );

    test(
      'a scan with NFC turned off asks for NFC and does not open a session',
      () async {
        when(
          () => tags.availability(),
        ).thenAnswer((_) async => TagAvailability.disabled);
        await cubit.scanTag();
        expect(cubit.state.tagStep, CarTagStep.off);
        verifyNever(() => tags.readTagId());
      },
    );

    test('save sends the scanned tag; Remove drops it', () async {
      fillValid();
      when(() => tags.readTagId()).thenAnswer((_) async => uid);
      await cubit.scanTag();
      cubit.removeTag();
      expect(cubit.state.draft.tagId, isNull);
      await cubit.scanTag();
      when(() => cars.addCar(any())).thenAnswer((_) async => right(saved));
      await cubit.save();
      final sent =
          verify(() => cars.addCar(captureAny())).captured.single as CarDraft;
      expect(sent.tagId, uid);
    });

    test('a car can be saved without a tag', () async {
      fillValid();
      when(() => cars.addCar(any())).thenAnswer((_) async => right(saved));
      await cubit.save();
      final sent =
          verify(() => cars.addCar(captureAny())).captured.single as CarDraft;
      expect(sent.tagId, isNull);
    });

    test(
      'a tag on another car drops only the tag and keeps the rest',
      () async {
        fillValid();
        when(() => tags.readTagId()).thenAnswer((_) async => uid);
        await cubit.scanTag();
        when(() => cars.addCar(any())).thenAnswer(
          (_) async => left(const FuelFailure(FuelErrorCode.tagTaken)),
        );
        await cubit.save();
        expect(cubit.state.error, FuelErrorCode.tagTaken);
        expect(cubit.state.draft.tagId, isNull);
        expect(cubit.state.draft.plateInput, 'abd 1234');
        expect(cubit.state.canSave, isTrue);

        when(() => tags.readTagId()).thenAnswer((_) async => '04FFFFFFFFFF01');
        await cubit.scanTag();
        expect(
          cubit.state.error,
          isNull,
          reason: 'a new tag answers the error',
        );
      },
    );

    test('offline keeps the scanned tag', () async {
      fillValid();
      when(() => tags.readTagId()).thenAnswer((_) async => uid);
      await cubit.scanTag();
      when(
        () => cars.addCar(any()),
      ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
      await cubit.save();
      expect(cubit.state.error, FuelErrorCode.offline);
      expect(cubit.state.draft.tagId, uid);
    });

    test(
      'an edited car shows its paired tag until a new one is scanned',
      () async {
        await cubit.checkTagAvailability();
        cubit.startEdit(
          Car(
            id: 'c1',
            ownerId: 'o1',
            relation: CarRelation.owner,
            brand: 'Toyota',
            model: 'Camry',
            licensePlate: 'ABD1234',
            vehicleCategory: VehicleCategory.sedan,
            fuelType: FuelType.gasoline95,
            tankCapacityMl: 60000,
            hasTag: true,
            tagSuffix: '9A1B',
            updatedAt: DateTime.utc(2026),
          ),
        );
        expect(
          cubit.state.tagStep,
          CarTagStep.idle,
          reason: 'kept by startEdit',
        );
        expect(cubit.state.keepsPairedTag, isTrue);
        expect(cubit.state.tagSuffixShown, '9A1B');
        when(() => tags.readTagId()).thenAnswer((_) async => uid);
        await cubit.scanTag();
        expect(cubit.state.keepsPairedTag, isFalse);
        expect(cubit.state.tagSuffixShown, 'E6F7');
      },
    );

    test('closing the form ends any NFC session', () async {
      await cubit.close();
      verify(() => tags.stop()).called(greaterThanOrEqualTo(1));
    });
  });
}
