import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/capture_state.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/pump_capture_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/session/pump_capture_view.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/check_row.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/fuel_assets.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/fuel_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fuel_ui_test_helpers.dart';
import 'dashboard_capture_view_test.dart' show testEvidence;

class _MockPump extends MockCubit<CaptureState> implements PumpCaptureCubit {}

void main() {
  setUpAll(initUiTests);

  late _MockPump cubit;
  setUp(() {
    cubit = _MockPump();
    registerFallbackValue(const Size(1, 1));
    when(() => cubit.start(any())).thenAnswer((_) async {});
    when(() => cubit.rescan()).thenAnswer((_) async {});
    when(() => cubit.submit()).thenAnswer((_) async {});
    when(() => cubit.onAppInactive()).thenAnswer((_) async {});
    when(() => cubit.onAppResumed()).thenAnswer((_) async {});
    when(() => cubit.close()).thenAnswer((_) async {});
    when(() => cubit.toggleZoom()).thenAnswer((_) async {});
    when(() => cubit.toggleTorch()).thenAnswer((_) async {});
  });

  const reading = PumpReading(
    litersMl: 44720,
    litersDecimals: 2,
    unitPriceMilli: 2330,
    totalHalalas: 10420,
  );

  CaptureLocked<PumpReading> locked({
    Set<PumpWarning> warnings = const {},
    bool priceChecked = false,
  }) => CaptureLocked<PumpReading>(
    reading: reading,
    evidence: testEvidence,
    carFuelType: FuelType.gasoline95,
    warnings: warnings,
    priceChecked: priceChecked,
  );

  Future<void> pump(
    WidgetTester tester,
    CaptureState state, {
    Locale locale = const Locale('en'),
  }) async {
    stub(cubit, state);
    await pumpUi(
      tester,
      PumpCaptureView(
        previewBuilder: (_, __) => const ColoredBox(color: Colors.black12),
      ),
      providers: [BlocProvider<PumpCaptureCubit>.value(value: cubit)],
      locale: locale,
      textScale: 1.3,
    );
  }

  testWidgets('the three values and the fuel type are read-only text', (
    tester,
  ) async {
    await pump(tester, locked());
    expect(find.text('44.72 L'), findsOneWidget);
    expect(find.textContaining('104.20'), findsWidgets);
    expectNoTextInput(tester);
    expectNoRawFuelKeys(tester);
  });

  testWidgets('each warning shows its text and Continue stays enabled', (
    tester,
  ) async {
    const all = {
      PumpWarning.stationFuelUnsupported,
      PumpWarning.litersOverTank,
      PumpWarning.priceMismatch,
      PumpWarning.totalMismatch,
    };
    await pump(tester, locked(warnings: all));
    const keys = {
      PumpWarning.stationFuelUnsupported: 'fuel.capture.warn_station_fuel',
      PumpWarning.litersOverTank: 'fuel.capture.warn_liters_over_tank',
      PumpWarning.priceMismatch: 'fuel.capture.warn_price_mismatch',
      PumpWarning.totalMismatch: 'fuel.capture.warn_total_mismatch',
    };
    for (final e in keys.entries) {
      expect(find.byKey(ValueKey('warning-${e.key.name}')), findsOneWidget);
      expect(
        find.textContaining(tr(const Locale('en'), e.value)),
        findsOneWidget,
      );
    }
    final button = tester.widget<FilledButton>(
      find.byKey(const ValueKey('continue')),
    );
    expect(button.onPressed, isNotNull);
    // Four warnings at once make the panel scroll.
    await tester.ensureVisible(find.byKey(const ValueKey('continue')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('continue')));
    verify(() => cubit.submit()).called(1);
    expectNoTextInput(tester);
  });

  testWidgets('Arabic renders without overflow', (tester) async {
    await pump(
      tester,
      locked(warnings: {PumpWarning.priceMismatch}),
      locale: const Locale('ar'),
    );
    expectNoOverflow(tester);
    expectDirection(tester, const Locale('ar'));
    expectNoRawFuelKeys(tester);
  });

  group('the camera (PU-020–PU-022)', () {
    testWidgets('pump chips, the hint, the ring and the zoom', (tester) async {
      await pump(tester, const CaptureScanning());
      for (final k in ['chip-liters', 'chip-unitPrice', 'chip-total']) {
        expect(find.byKey(ValueKey(k)), findsOneWidget, reason: k);
      }
      expect(find.byKey(const ValueKey('chip-ciro-code')), findsNothing);
      expect(
        find.text(tr(const Locale('en'), 'fuel.capture.hint_pump')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('auto-read')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('zoom-toggle')));
      verify(() => cubit.toggleZoom()).called(1);
    });
  });

  group('the pump review (PU-052)', () {
    String en(String key) => tr(const Locale('en'), key);

    testWidgets('the header, the photo mark and the check heading', (
      tester,
    ) async {
      await pump(tester, locked(priceChecked: true));
      expect(find.text(en('fuel.capture.pump_review_title')), findsOneWidget);
      expect(find.text('Step 2 of 4'), findsOneWidget);
      expect(find.text(en('fuel.capture.photo_read')), findsOneWidget);
      expect(find.text(en('fuel.capture.check_title')), findsOneWidget);
      expect(find.text(en('fuel.capture.check_hint')), findsOneWidget);
    });

    testWidgets('the data card: amount, liters, price, price match', (
      tester,
    ) async {
      await pump(tester, locked(priceChecked: true));
      for (final svg in [
        FuelAssets.wallet,
        FuelAssets.drop,
        FuelAssets.fuel,
        FuelAssets.shield,
      ]) {
        expect(findSvg(svg), findsOneWidget, reason: svg);
      }
      expect(find.text(en('fuel.capture.price_match_ok')), findsOneWidget);
    });

    testWidgets('a price mismatch turns its row into a warning', (
      tester,
    ) async {
      await pump(
        tester,
        locked(priceChecked: true, warnings: {PumpWarning.priceMismatch}),
      );
      expect(find.text(en('fuel.capture.price_match_no')), findsOneWidget);
      final circle = tester.widget<StatusCircle>(
        find.descendant(
          of: find.byKey(const ValueKey('price-match')),
          matching: find.byType(StatusCircle),
        ),
      );
      expect(circle.warning, isTrue);
    });

    testWidgets('Next: photograph the odometer, and Retake', (tester) async {
      await pump(tester, locked());
      final next = find.byKey(const ValueKey('continue'));
      final retake = find.byKey(const ValueKey('rescan'));
      expect(
        find.descendant(
          of: next,
          matching: find.text(en('fuel.capture.next_photograph_odometer')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: retake,
          matching: find.text(en('fuel.capture.retake')),
        ),
        findsOneWidget,
      );
      expect(tester.getSize(next).height, FuelSizes.reviewPrimary);
      expect(tester.getSize(retake).height, FuelSizes.reviewSecondary);
      await tester.tap(retake);
      verify(() => cubit.rescan()).called(1);
    });
  });
}
