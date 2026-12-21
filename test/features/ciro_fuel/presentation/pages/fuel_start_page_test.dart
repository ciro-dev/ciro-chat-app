import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_session.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/station.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_start_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/start/fuel_start_page.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/fuel_assets.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/fuel_style.dart';
import 'package:camera/camera.dart' show CameraPreview;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fuel_ui_test_helpers.dart';

class _MockStart extends MockCubit<FuelStartState> implements FuelStartCubit {}

void main() {
  setUpAll(initUiTests);

  late _MockStart cubit;
  setUp(() {
    cubit = _MockStart();
    when(() => cubit.init()).thenAnswer((_) async {});
    when(() => cubit.recheck()).thenAnswer((_) async {});
    when(() => cubit.onAppPaused()).thenAnswer((_) async {});
    when(() => cubit.reset()).thenReturn(null);
    when(() => cubit.startWithTag()).thenAnswer((_) async {});
    when(() => cubit.close()).thenAnswer((_) async {});
  });

  Future<void> pump(
    WidgetTester tester,
    FuelStartState state, {
    Locale locale = const Locale('en'),
    bool android = true,
    double scale = 1,
  }) async {
    stub(cubit, state);
    await pumpUi(
      tester,
      FuelStartPage(isAndroid: android),
      providers: [BlocProvider<FuelStartCubit>.value(value: cubit)],
      locale: locale,
      textScale: scale,
    );
  }

  testWidgets('the four steps and the partner reminder show', (tester) async {
    await pump(tester, const StartReady(TagAvailability.enabled));
    for (var i = 1; i <= 4; i++) {
      expect(find.byKey(ValueKey('step-$i')), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('reminder')), findsOneWidget);
    expectNoRawFuelKeys(tester);
  });

  testWidgets('NFC enabled → the tap prompt and QR', (tester) async {
    await pump(tester, const StartReady(TagAvailability.enabled));
    expect(find.byKey(const ValueKey('tap-prompt')), findsOneWidget);
    expect(find.byKey(const ValueKey('scan-qr')), findsOneWidget);
    expect(find.byKey(const ValueKey('nfc-settings')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('tap')));
    verify(() => cubit.startWithTag()).called(1);
  });

  testWidgets('NFC off on Android → QR plus Open NFC settings', (tester) async {
    await pump(tester, const StartReady(TagAvailability.disabled));
    expect(find.byKey(const ValueKey('tap-prompt')), findsNothing);
    expect(find.byKey(const ValueKey('scan-qr')), findsOneWidget);
    expect(find.byKey(const ValueKey('nfc-settings')), findsOneWidget);
  });

  testWidgets('NFC off on iOS has no settings link', (tester) async {
    await pump(
      tester,
      const StartReady(TagAvailability.disabled),
      android: false,
    );
    expect(find.byKey(const ValueKey('nfc-settings')), findsNothing);
  });

  testWidgets('NFC unsupported → QR only', (tester) async {
    await pump(tester, const StartReady(TagAvailability.unsupported));
    expect(find.byKey(const ValueKey('tap-prompt')), findsNothing);
    expect(find.byKey(const ValueKey('nfc-settings')), findsNothing);
    expect(find.byKey(const ValueKey('scan-qr')), findsOneWidget);
  });

  group('the prototype layout (PU-010–PU-013)', () {
    final camry = Car(
      id: 'c1',
      ownerId: 'd1',
      relation: CarRelation.driver,
      brand: 'Toyota',
      model: 'Camry',
      licensePlate: 'ABC1234',
      vehicleCategory: VehicleCategory.sedan,
      fuelType: FuelType.gasoline95,
      tankCapacityMl: 60000,
      hasTag: true,
      updatedAt: DateTime(2026),
    );

    testWidgets('one fuelable car → the hero card names it', (tester) async {
      await pump(
        tester,
        StartReady(TagAvailability.enabled, assignedCar: camry),
      );
      expect(find.byKey(const ValueKey('vehicle-hero')), findsOneWidget);
      expect(find.text('Toyota Camry'), findsOneWidget);
      expect(find.text('ABC1234'), findsOneWidget);
      expect(find.byKey(const ValueKey('identify-car')), findsNothing);
    });

    testWidgets('no assigned car → the neutral prompt', (tester) async {
      await pump(tester, const StartReady(TagAvailability.enabled));
      expect(find.byKey(const ValueKey('identify-car')), findsOneWidget);
      expect(
        find.text(tr(const Locale('en'), 'fuel.start.identify_car')),
        findsOneWidget,
      );
    });

    testWidgets('the four steps use the prototype icons', (tester) async {
      await pump(tester, const StartReady(TagAvailability.enabled));
      final icons = [
        FuelAssets.qr,
        FuelAssets.greenFuel,
        FuelAssets.car,
        FuelAssets.credit,
      ];
      for (var i = 0; i < icons.length; i++) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('step-${i + 1}')),
            matching: findSvg(icons[i]),
          ),
          findsOneWidget,
          reason: icons[i],
        );
      }
      expect(findSvg(FuelAssets.pin), findsOneWidget);
    });

    testWidgets('Start is 56 px and says fuel.start.begin', (tester) async {
      await pump(tester, const StartReady(TagAvailability.enabled));
      final start = find.byKey(const ValueKey('tap'));
      expect(tester.getSize(start).height, FuelSizes.button);
      expect(
        find.descendant(
          of: start,
          matching: find.text(tr(const Locale('en'), 'fuel.start.begin')),
        ),
        findsOneWidget,
      );
    });

    testWidgets('without NFC, Start scans the car QR code', (tester) async {
      await pump(tester, const StartReady(TagAvailability.unsupported));
      expect(find.byKey(const ValueKey('tap')), findsNothing);
      final start = find.byKey(const ValueKey('scan-qr'));
      expect(tester.getSize(start).height, FuelSizes.button);
    });

    testWidgets('Start opens the tag prompt, never a camera', (tester) async {
      await pump(tester, const StartReady(TagAvailability.enabled));
      await tester.tap(find.byKey(const ValueKey('tap')));
      verify(() => cubit.startWithTag()).called(1);
      await pump(tester, const StartReadingTag());
      expect(
        find.text(tr(const Locale('en'), 'fuel.start.tap_waiting')),
        findsOneWidget,
      );
      expect(find.byType(CameraPreview), findsNothing);
    });

    for (final locale in kLocales) {
      testWidgets('with a car, ${locale.languageCode} at 2x', (tester) async {
        await pump(
          tester,
          StartReady(TagAvailability.enabled, assignedCar: camry),
          locale: locale,
          scale: 2,
        );
        expectNoOverflow(tester);
        expectNoRawFuelKeys(tester);
      });
    }
  });

  group('each error code shows its fuel.errors text', () {
    for (final code in [
      FuelErrorCode.tagNotLinked,
      FuelErrorCode.notAtStation,
      FuelErrorCode.stationInactive,
      FuelErrorCode.notDriverOfCar,
      FuelErrorCode.carIncomplete,
      FuelErrorCode.carBusy,
      FuelErrorCode.offline,
    ]) {
      testWidgets('$code', (tester) async {
        await pump(tester, StartError(code));
        expect(
          find.text(tr(const Locale('en'), 'fuel.errors.${code.name}')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('try-again')));
        verify(() => cubit.reset()).called(1);
      });
    }
  });

  testWidgets('QR not a Ciro code', (tester) async {
    await pump(tester, const StartQrNotCiro());
    expect(
      find.text(tr(const Locale('en'), 'fuel.start.qr_not_ciro')),
      findsOneWidget,
    );
  });

  testWidgets('location denied forever shows the Settings link', (
    tester,
  ) async {
    await pump(
      tester,
      const StartLocationProblem(LocationProblem.deniedForever),
    );
    expect(find.byKey(const ValueKey('location-settings')), findsOneWidget);
    expect(
      find.text(tr(const Locale('en'), 'fuel.start.location_denied_forever')),
      findsOneWidget,
    );
  });

  testWidgets('location denied (askable) has no Settings link, only retry', (
    tester,
  ) async {
    await pump(tester, const StartLocationProblem(LocationProblem.denied));
    expect(find.byKey(const ValueKey('location-settings')), findsNothing);
    expect(find.byKey(const ValueKey('try-again')), findsOneWidget);
  });

  testWidgets('location service off and timeout have their own text', (
    tester,
  ) async {
    await pump(tester, const StartLocationProblem(LocationProblem.serviceOff));
    expect(
      find.text(tr(const Locale('en'), 'fuel.start.location_service_off')),
      findsOneWidget,
    );
    await pump(tester, const StartLocationProblem(LocationProblem.timeout));
    expect(
      find.text(tr(const Locale('en'), 'fuel.start.location_timeout')),
      findsOneWidget,
    );
  });

  group('success', () {
    final started = StartedSession(
      session: FuelSession(
        id: 'v1',
        carId: 'c1',
        driverId: 'd1',
        stationId: 'st1',
        status: SessionStatus.tagScanned,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      ),
      car: Car(
        id: 'c1',
        ownerId: 'd1',
        relation: CarRelation.owner,
        brand: 'Toyota',
        model: 'Camry',
        licensePlate: 'ABC1234',
        vehicleCategory: VehicleCategory.sedan,
        fuelType: FuelType.gasoline95,
        tankCapacityMl: 60000,
        hasTag: true,
        updatedAt: DateTime(2026),
      ),
      station: const Station(
        id: 'st1',
        name: 'Ciro Station',
        address: 'Riyadh',
        lat: 0,
        lng: 0,
        fuelTypes: {FuelType.gasoline95},
        isActive: true,
      ),
    );

    testWidgets('the summary card shows the car and the station', (
      tester,
    ) async {
      await pump(tester, StartStarted(started));
      expect(find.text('Toyota Camry'), findsOneWidget);
      expect(find.text('ABC1234'), findsOneWidget);
      expect(find.text('Ciro Station'), findsOneWidget);
      expect(find.byKey(const ValueKey('continue')), findsOneWidget);
    });

    testWidgets('the low-balance hint shows with the balance for the owner', (
      tester,
    ) async {
      await pump(
        tester,
        StartStarted(started, hint: const LowBalanceHint(balanceHalalas: 5000)),
      );
      expect(find.textContaining('50.00'), findsOneWidget);
    });

    testWidgets('a driver hint has no balance', (tester) async {
      await pump(tester, StartStarted(started, hint: const LowBalanceHint()));
      expect(
        find.text(tr(const Locale('en'), 'fuel.start.low_balance_driver')),
        findsOneWidget,
      );
    });
  });

  for (final locale in kLocales) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('lays out in ${locale.languageCode} at ${scale}x', (
        tester,
      ) async {
        await pump(
          tester,
          const StartReady(TagAvailability.disabled),
          locale: locale,
          scale: scale,
        );
        expectNoOverflow(tester);
        expectDirection(tester, locale);
        expectNoRawFuelKeys(tester);
      });
    }
  }
}
