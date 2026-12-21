import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car_draft.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/cars_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/services/car_tag_reader.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/car_form_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/cars/car_form_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

import '../fuel_ui_test_helpers.dart';

class _Cars extends Mock implements CarsRepository {}

class _Tags extends Mock implements CarTagReader {}

class _FakeDraft extends Fake implements CarDraft {}

void main() {
  setUpAll(() {
    initUiTests();
    dotenv.loadFromString(envString: 'API_URL=http://localhost');
    registerFallbackValue(_FakeDraft());
  });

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
    tankCapacityMl: 60000,
    lifetimeKm: 1000,
    imageUrl: '/uploads/a.jpg',
    updatedAt: DateTime.utc(2026, 5, 1),
  );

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

  Future<void> pump(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double scale = 2,
    bool android = false,
  }) => pumpUi(
    tester,
    CarFormPage(isAndroid: android),
    providers: [BlocProvider<CarFormCubit>.value(value: cubit)],
    locale: locale,
    textScale: scale,
    height: 2600,
  );

  Finder field(String key) => find.byKey(ValueKey('$key-new'));

  Future<void> type(WidgetTester tester, String key, String text) async {
    await tester.enterText(field(key), text);
    await tester.pump();
  }

  Future<void> fillValid(WidgetTester tester) async {
    await type(tester, 'car-brand', 'Toyota');
    await type(tester, 'car-model', 'Camry');
    await type(tester, 'car-plate', 'abd 1234');
    await type(tester, 'car-tank', '60');
    await type(tester, 'car-km', '1000');
    cubit
      ..setVehicleCategory(VehicleCategory.sedan)
      ..setFuelType(FuelType.gasoline95);
    await tester.pump();
  }

  bool saveEnabled(WidgetTester tester) =>
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('car-save')))
          .onPressed !=
      null;

  for (final locale in kLocales) {
    testWidgets('lays out in ${locale.languageCode} with the plate help', (
      tester,
    ) async {
      await pump(tester, locale: locale);
      expect(find.text(tr(locale, 'fuel.cars.plate_help')), findsOneWidget);
      expect(saveEnabled(tester), isFalse);
      expectNoRawFuelKeys(tester);
      expectNoOverflow(tester);
      expectDirection(tester, locale);
    });
  }

  testWidgets('a plate with a letter KSA does not use says so', (tester) async {
    await pump(tester);
    await type(tester, 'car-plate', 'ABC1234');
    expect(
      find.text(tr(const Locale('en'), 'fuel.cars.plate_error.invalid')),
      findsOneWidget,
    );
  });

  testWidgets(
    'Latin and Arabic letters together get the mixed-script message',
    (tester) async {
      await pump(tester);
      await type(tester, 'car-plate', 'ABد1234');
      expect(
        find.text(tr(const Locale('en'), 'fuel.cars.plate_error.mixedScripts')),
        findsOneWidget,
      );
    },
  );

  testWidgets('an Arabic plate is accepted', (tester) async {
    await pump(tester);
    await type(tester, 'car-plate', 'أبد١٢٣٤');
    expect(find.textContaining('not a valid'), findsNothing);
    expect(cubit.state.errorFor(CarFormField.plate), isNull);
  });

  // The server picks the car image from brand and model (API.md §5).
  testWidgets('there is no photo field; valid fields enable Save', (
    tester,
  ) async {
    await pump(tester);
    expect(find.byKey(const ValueKey('car-photo')), findsNothing);
    expect(find.byKey(const ValueKey('car-photo-button')), findsNothing);
    expect(saveEnabled(tester), isFalse);
    await fillValid(tester);
    expect(saveEnabled(tester), isTrue);
  });

  for (final bad in ['0', '300.5', '60.1234', 'abc']) {
    testWidgets('Save is disabled for a tank of "$bad"', (tester) async {
      await pump(tester);
      await fillValid(tester);
      expect(saveEnabled(tester), isTrue);
      await type(tester, 'car-tank', bad);
      expect(saveEnabled(tester), isFalse);
      expect(find.byType(TextFormField), findsWidgets);
    });
  }

  testWidgets('a tank error shows under the field', (tester) async {
    await pump(tester);
    await type(tester, 'car-tank', '0');
    expect(
      find.text(tr(const Locale('en'), 'fuel.cars.errors.tank_range')),
      findsOneWidget,
    );
    await type(tester, 'car-tank', '60.1234');
    expect(
      find.text(tr(const Locale('en'), 'fuel.cars.errors.decimals')),
      findsOneWidget,
    );
  });

  testWidgets('"already registered" keeps what was typed', (tester) async {
    when(() => cars.addCar(any())).thenAnswer(
      (_) async => left(const FuelFailure(FuelErrorCode.plateTaken)),
    );
    await pump(tester);
    await fillValid(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('car-save')));
    await tester.tap(find.byKey(const ValueKey('car-save')));
    await tester.pump();
    await tester.pump();
    expect(
      find.text(tr(const Locale('en'), 'fuel.errors.plateTaken')),
      findsOneWidget,
    );
    expect(find.text('abd 1234'), findsOneWidget);
    expect(find.text('Toyota'), findsOneWidget);
    expect(
      saveEnabled(tester),
      isTrue,
      reason: 'the user can fix the plate and retry',
    );
  });

  testWidgets('offline says the save needs a connection', (tester) async {
    when(
      () => cars.addCar(any()),
    ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
    await pump(tester);
    await fillValid(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('car-save')));
    await tester.tap(find.byKey(const ValueKey('car-save')));
    await tester.pump();
    await tester.pump();
    expect(
      find.text(tr(const Locale('en'), 'fuel.errors.offline')),
      findsOneWidget,
    );
  });

  testWidgets('the ownership choice is saved with the draft', (tester) async {
    await pump(tester);
    await tester.ensureVisible(
      find.byKey(const ValueKey('ownership-business')),
    );
    await tester.tap(find.byKey(const ValueKey('ownership-business')));
    await tester.pump();
    expect(cubit.state.draft.ownershipCategory, OwnershipCategory.business);
  });

  testWidgets('edit shows the car and the title says so', (tester) async {
    cubit.startEdit(saved);
    await pump(tester);
    expect(
      find.text(tr(const Locale('en'), 'fuel.cars.edit_title')),
      findsOneWidget,
    );
    expect(find.text('Toyota'), findsOneWidget);
    expect(find.text('ABD1234'), findsOneWidget);
    expect(find.text('60'), findsOneWidget);
    expect(saveEnabled(tester), isTrue);
  });

  group('car tag (FR-069)', () {
    const uid = '04A2B3C4D5E6F7';
    final tagRow = find.byKey(const ValueKey('car-tag-field'));
    String tagText(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const ValueKey('tag-text'))).data!;

    Future<void> withNfc(TagAvailability a) async {
      when(() => tags.availability()).thenAnswer((_) async => a);
      await cubit.checkTagAvailability();
    }

    testWidgets('a phone without NFC has no tag row', (tester) async {
      await withNfc(TagAvailability.unsupported);
      await pump(tester);
      expect(tagRow, findsNothing);
    });

    for (final locale in kLocales) {
      testWidgets(
        'the row lays out in ${locale.languageCode}, scan only, no text field',
        (tester) async {
          await withNfc(TagAvailability.enabled);
          await pump(tester, locale: locale);
          expect(tagRow, findsOneWidget);
          expect(
            find.descendant(of: tagRow, matching: find.byType(TextField)),
            findsNothing,
            reason: 'the tag is scanned, never typed',
          );
          expect(find.byKey(const ValueKey('tag-scan')), findsOneWidget);
          expectNoRawFuelKeys(tester);
          expectNoOverflow(tester);
        },
      );
    }

    testWidgets('a scanned tag shows its last 4 characters only', (
      tester,
    ) async {
      await withNfc(TagAvailability.enabled);
      when(() => tags.readTagId()).thenAnswer((_) async => uid);
      await pump(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('tag-scan')));
      await tester.tap(find.byKey(const ValueKey('tag-scan')));
      await tester.pump();
      await tester.pump();
      expect(tagText(tester), contains('E6F7'));
      expect(find.textContaining(uid), findsNothing);
      expect(find.byKey(const ValueKey('tag-rescan')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tag-remove')));
      await tester.pump();
      expect(cubit.state.draft.tagId, isNull);
      expect(find.byKey(const ValueKey('tag-scan')), findsOneWidget);
    });

    testWidgets('NFC off links to the setting on Android only', (tester) async {
      await withNfc(TagAvailability.disabled);
      await pump(tester, android: true);
      expect(tagText(tester), tr(const Locale('en'), 'fuel.cars.tag.nfc_off'));
      expect(find.byKey(const ValueKey('tag-nfc-settings')), findsOneWidget);
    });

    testWidgets('NFC off on iOS has no settings link', (tester) async {
      await withNfc(TagAvailability.disabled);
      await pump(tester);
      expect(find.byKey(const ValueKey('tag-nfc-settings')), findsNothing);
    });

    testWidgets('a tag on another car says so and keeps the other fields', (
      tester,
    ) async {
      await withNfc(TagAvailability.enabled);
      when(() => tags.readTagId()).thenAnswer((_) async => uid);
      when(() => cars.addCar(any())).thenAnswer(
        (_) async => left(const FuelFailure(FuelErrorCode.tagTaken)),
      );
      await pump(tester);
      await fillValid(tester);
      await cubit.scanTag();
      await tester.pump();
      await tester.ensureVisible(find.byKey(const ValueKey('car-save')));
      await tester.tap(find.byKey(const ValueKey('car-save')));
      await tester.pump();
      await tester.pump();
      expect(
        find.text(tr(const Locale('en'), 'fuel.errors.tagTaken')),
        findsOneWidget,
      );
      expect(find.text('abd 1234'), findsOneWidget);
      expect(saveEnabled(tester), isTrue);
    });

    testWidgets('an edited car shows its paired tag with Replace', (
      tester,
    ) async {
      await withNfc(TagAvailability.enabled);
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
      await pump(tester);
      expect(tagText(tester), contains('9A1B'));
      expect(
        find.text(tr(const Locale('en'), 'fuel.cars.tag.replace')),
        findsOneWidget,
      );
    });
  });
}
