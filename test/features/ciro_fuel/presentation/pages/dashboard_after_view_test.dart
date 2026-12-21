import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/capture_state.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/dashboard_capture_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/session/dashboard_capture_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fuel_ui_test_helpers.dart';
import 'dashboard_capture_view_test.dart'
    show MockDashboardCubit, newDashboardCubit, testEvidence;

void main() {
  setUpAll(initUiTests);

  late MockDashboardCubit cubit;
  setUp(() => cubit = newDashboardCubit());

  // The gauge shows on step 3 only when no step-1 level was saved (e.g. a
  // session restored on another phone); the usual case is covered below.
  Future<void> pump(
    WidgetTester tester,
    CaptureLocked<DashboardReading> state, {
    Locale locale = const Locale('en'),
    bool askTankLevel = true,
  }) async {
    stub(cubit, state);
    await pumpUi(
      tester,
      DashboardCaptureView(
        mode: DashboardCaptureMode.after,
        capacityMl: 60000,
        askTankLevel: askTankLevel,
        previewBuilder: (_, __) => const ColoredBox(color: Colors.black12),
      ),
      providers: [BlocProvider<DashboardCaptureCubit>.value(value: cubit)],
      locale: locale,
      textScale: 1.3,
    );
  }

  CaptureLocked<DashboardReading> locked({
    GaugePosition? gauge,
    Set<PumpWarning> warnings = const {},
    SubmitState submit = const SubmitIdle(),
    bool stepSent = false,
  }) => CaptureLocked<DashboardReading>(
    reading: const DashboardReading(odometerKm: 84300, dteKm: 300),
    evidence: testEvidence,
    gauge: gauge,
    warnings: warnings,
    submit: submit,
    stepSent: stepSent,
  );

  FilledButton continueButton(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byKey(const ValueKey('continue')));

  testWidgets(
    'with the step-1 level saved, no gauge shows and Continue works',
    (tester) async {
      await pump(tester, locked(), askTankLevel: false);
      for (final p in GaugePosition.values) {
        expect(find.byKey(ValueKey('gauge-${p.name}')), findsNothing);
      }
      expect(continueButton(tester).onPressed, isNotNull);
      await tester.tap(find.byKey(const ValueKey('continue')));
      verify(() => cubit.submit()).called(1);
    },
  );

  testWidgets('no gauge is preselected and Continue stays disabled', (
    tester,
  ) async {
    await pump(tester, locked());
    for (final p in GaugePosition.values) {
      final chip = tester.widget<ChoiceChip>(
        find.byKey(ValueKey('gauge-${p.name}')),
      );
      expect(chip.selected, isFalse, reason: p.name);
    }
    expect(continueButton(tester).onPressed, isNull);
    expectNoTextInput(tester);
    expectNoRawFuelKeys(tester);
  });

  testWidgets('a pick enables Continue', (tester) async {
    await pump(tester, locked(gauge: GaugePosition.half));
    expect(continueButton(tester).onPressed, isNotNull);
    await tester.tap(find.byKey(const ValueKey('continue')));
    verify(() => cubit.submit()).called(1);
  });

  testWidgets('the fallback asks where the gauge was before fueling', (
    tester,
  ) async {
    await pump(tester, locked());
    expect(
      find.text(tr(const Locale('en'), 'fuel.capture.gauge_title_before')),
      findsOneWidget,
    );
    expect(
      find.text(tr(const Locale('en'), 'fuel.capture.gauge_title')),
      findsNothing,
    );
  });

  testWidgets('tapping a gauge position tells the cubit', (tester) async {
    await pump(tester, locked());
    await tester.tap(find.byKey(const ValueKey('gauge-quarter')));
    verify(() => cubit.pickGauge(GaugePosition.quarter)).called(1);
  });

  testWidgets('¾ of a 60 L tank shows 45.000 L', (tester) async {
    await pump(tester, locked(gauge: GaugePosition.threeQuarters));
    expect(find.textContaining('45.000'), findsOneWidget);
    expect(find.textContaining('15.000'), findsOneWidget);
  });

  testWidgets('the odometer-drop warning shows and does not block', (
    tester,
  ) async {
    await pump(
      tester,
      locked(gauge: GaugePosition.half, warnings: {PumpWarning.odometerDrop}),
    );
    expect(find.byKey(const ValueKey('warning-odometerDrop')), findsOneWidget);
    expect(
      find.textContaining(
        tr(const Locale('en'), 'fuel.capture.warn_odometer_drop'),
      ),
      findsOneWidget,
    );
    expect(continueButton(tester).onPressed, isNotNull);
  });

  testWidgets(
    'Finish shows after a failed complete and hides Rescan and the gauge',
    (tester) async {
      await pump(
        tester,
        locked(
          gauge: GaugePosition.half,
          stepSent: true,
          submit: const SubmitFailed(FuelErrorCode.offline),
        ),
      );
      expect(
        find.text(tr(const Locale('en'), 'fuel.capture.finish')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('rescan')), findsNothing);
      expect(find.byKey(const ValueKey('gauge-half')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('finish')));
      verify(() => cubit.submit()).called(1);
    },
  );

  testWidgets('Arabic renders right-to-left without overflow', (tester) async {
    await pump(
      tester,
      locked(gauge: GaugePosition.full),
      locale: const Locale('ar'),
    );
    expectNoOverflow(tester);
    expectDirection(tester, const Locale('ar'));
    expectNoRawFuelKeys(tester);
  });
}
