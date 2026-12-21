import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_session.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/station.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/capture_state.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/dashboard_capture_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/session/dashboard_capture_view.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/evidence_image.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/fuel_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../evidence_test_support.dart';
import '../fuel_ui_test_helpers.dart';
import 'dashboard_capture_view_test.dart'
    show MockDashboardCubit, newDashboardCubit, testEvidence;

/// The step 4 review (PU-050–PU-053): three tabs over three photos, a data
/// card per photo, Confirm data, Finish and Retake.
void main() {
  setUpAll(() {
    initUiTests();
    useOfflineEvidenceCache();
    // evidenceUrl reads the API base URL.
    dotenv.loadFromString(envString: 'API_URL=http://localhost');
  });
  tearDownAll(() => EvidenceImage.standIn = null);

  late MockDashboardCubit cubit;
  setUp(() => cubit = newDashboardCubit());

  String en(String key) => tr(const Locale('en'), key);

  final camry = Car(
    id: 'c1',
    ownerId: 'o1',
    relation: CarRelation.driver,
    brand: 'Toyota',
    model: 'Camry',
    licensePlate: 'ABC1234',
    vehicleCategory: VehicleCategory.sedan,
    tankCapacityMl: 60000,
    updatedAt: DateTime(2026),
  );
  const station = Station(
    id: 'st1',
    name: 'Ciro Station',
    address: 'Riyadh',
    lat: 0,
    lng: 0,
    fuelTypes: {FuelType.gasoline95},
    isActive: true,
  );

  FuelSession session({DashboardReading? before}) => FuelSession(
    id: 'v1',
    carId: 'c1',
    driverId: 'd1',
    stationId: 'st1',
    status: SessionStatus.pumpDone,
    litersMl: 44720,
    unitPriceMilli: 2330,
    totalHalalas: 10420,
    publishedPriceMilli: 2330,
    readings: SessionReadings(before: before),
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );

  const savedBefore = DashboardReading(
    odometerKm: 84210,
    dteKm: 420,
    qrRead: true,
    ciroCodeMatches: true,
  );

  CaptureLocked<DashboardReading> locked({
    Set<PumpWarning> warnings = const {},
    bool stepSent = false,
  }) => CaptureLocked<DashboardReading>(
    reading: const DashboardReading(odometerKm: 84300, dteKm: 900),
    evidence: testEvidence,
    warnings: warnings,
    stepSent: stepSent,
  );

  Future<void> pump(
    WidgetTester tester,
    CaptureLocked<DashboardReading> state, {
    FuelSession? s,
    Locale locale = const Locale('en'),
    double scale = 1,
  }) async {
    stub(cubit, state);
    await pumpUi(
      tester,
      DashboardCaptureView(
        mode: DashboardCaptureMode.after,
        capacityMl: 60000,
        askTankLevel: false,
        car: camry,
        station: station,
        session: s ?? session(before: savedBefore),
        tankLevelBeforeMl: 15000,
        previewBuilder: (_, _) => const ColoredBox(color: Colors.black12),
      ),
      providers: [BlocProvider<DashboardCaptureCubit>.value(value: cubit)],
      locale: locale,
      textScale: scale,
    );
  }

  Future<void> openTab(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }

  testWidgets('the header, the three tabs and the after photo first', (
    tester,
  ) async {
    await pump(tester, locked());
    expect(find.text(en('fuel.capture.step4_title')), findsOneWidget);
    expect(find.text('Step 4 of 4'), findsOneWidget);
    for (final k in ['tab-before', 'tab-pump', 'tab-after']) {
      expect(find.byKey(ValueKey(k)), findsOneWidget, reason: k);
    }
    expect(find.text(en('fuel.capture.check_title')), findsOneWidget);
    // The odometer-after card: the new reading, liters added, the station.
    expect(find.text(en('fuel.capture.odometer_after')), findsOneWidget);
    expect(find.text(en('fuel.capture.liters_added')), findsOneWidget);
    expect(find.text('Ciro Station'), findsOneWidget);
    expect(find.text(en('fuel.capture.all_documented')), findsOneWidget);
    expect(find.byKey(const ValueKey('evidence')), findsOneWidget);
  });

  testWidgets('a tab moves the carousel and the card follows', (tester) async {
    await pump(tester, locked());
    await openTab(tester, 'tab-pump');
    expect(find.text(en('fuel.capture.price_match_ok')), findsOneWidget);
    expect(find.text('44.72 L'), findsOneWidget);
    expect(
      find.byKey(
        ValueKey('evidence-url:${evidenceUrl('v1', CaptureStep.pump)}'),
      ),
      findsOneWidget,
    );
    await openTab(tester, 'tab-before');
    expect(find.text(en('fuel.capture.odometer_before')), findsOneWidget);
    expect(find.textContaining('84,210'), findsOneWidget);
    expect(find.text(en('fuel.capture.verified')), findsOneWidget);
    expect(find.textContaining('Toyota Camry'), findsOneWidget);
  });

  testWidgets('swiping the photos moves the tabs too', (tester) async {
    await pump(tester, locked());
    await tester.fling(
      find.byKey(const ValueKey('step4-photos')),
      Offset(
        tester.getSize(find.byKey(const ValueKey('step4-photos'))).width,
        0,
      ),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.text(en('fuel.capture.price_match_ok')), findsOneWidget);
  });

  testWidgets('no saved step 1 reading → "—"', (tester) async {
    await pump(tester, locked(), s: session());
    await openTab(tester, 'tab-before');
    expect(find.text('—'), findsWidgets);
    expect(find.text(en('fuel.capture.verified')), findsNothing);
  });

  testWidgets('Confirm data sends the after step and finishes', (tester) async {
    await pump(tester, locked());
    final confirm = find.byKey(const ValueKey('continue'));
    expect(
      find.descendant(
        of: confirm,
        matching: find.text(en('fuel.capture.confirm_data')),
      ),
      findsOneWidget,
    );
    expect(tester.getSize(confirm).height, FuelSizes.reviewPrimary);
    await tester.tap(confirm);
    verify(() => cubit.submit()).called(1);
  });

  testWidgets('Retake rescans the after step only, from any tab', (
    tester,
  ) async {
    await pump(tester, locked());
    await openTab(tester, 'tab-pump');
    await tester.tap(find.byKey(const ValueKey('rescan')));
    verify(() => cubit.rescan()).called(1);
  });

  testWidgets('the odometer drop is a warning row and does not block', (
    tester,
  ) async {
    await pump(tester, locked(warnings: {PumpWarning.odometerDrop}));
    expect(find.byKey(const ValueKey('warning-odometerDrop')), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('continue')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('a failed finish offers Finish alone', (tester) async {
    await pump(tester, locked(stepSent: true));
    expect(find.byKey(const ValueKey('continue')), findsNothing);
    expect(find.byKey(const ValueKey('rescan')), findsNothing);
    final finish = find.byKey(const ValueKey('finish'));
    expect(
      find.descendant(
        of: finish,
        matching: find.text(en('fuel.capture.finish')),
      ),
      findsOneWidget,
    );
    await tester.tap(finish);
    verify(() => cubit.submit()).called(1);
  });

  for (final locale in kLocales) {
    testWidgets('lays out in ${locale.languageCode} at 2x', (tester) async {
      await pump(tester, locked(), locale: locale, scale: 2);
      expectNoOverflow(tester);
      expectNoRawFuelKeys(tester);
      await openTab(tester, 'tab-before');
      expectNoOverflow(tester);
    });
  }
}
