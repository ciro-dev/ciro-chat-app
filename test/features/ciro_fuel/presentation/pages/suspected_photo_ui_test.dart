import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/capture_state.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/dashboard_capture_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/pump_capture_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/session/dashboard_capture_view.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/session/pump_capture_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fuel_ui_test_helpers.dart';
import 'dashboard_capture_view_test.dart' show newDashboardCubit, testEvidence;

class _MockPump extends MockCubit<CaptureState> implements PumpCaptureCubit {}

/// What the driver sees around a suspected photo (FR-090 to FR-092).
void main() {
  setUpAll(initUiTests);

  String t(Locale l, String key, [Map<String, String> args = const {}]) =>
      tr(l, key, args: args);
  const en = Locale('en');

  const suspected = DashboardReading(
    odometerKm: 84210,
    dteKm: 420,
    photoSuspected: true,
  );

  Future<void> pumpDashboard(
    WidgetTester tester,
    CaptureState state, {
    Locale locale = en,
    double scale = 1,
    DashboardCaptureMode mode = DashboardCaptureMode.before,
  }) async {
    final cubit = newDashboardCubit();
    stub(cubit, state);
    await pumpUi(
      tester,
      DashboardCaptureView(
        mode: mode,
        capacityMl: 60000,
        sideways: false,
        previewBuilder: (_, _) => const ColoredBox(color: Colors.black12),
      ),
      providers: [BlocProvider<DashboardCaptureCubit>.value(value: cubit)],
      locale: locale,
      textScale: scale,
    );
  }

  Future<void> pumpPump(
    WidgetTester tester,
    CaptureState state, {
    Locale locale = en,
  }) async {
    final cubit = _MockPump();
    registerFallbackValue(const Size(1, 1));
    when(() => cubit.start(any())).thenAnswer((_) async {});
    when(() => cubit.onAppInactive()).thenAnswer((_) async {});
    when(() => cubit.onAppResumed()).thenAnswer((_) async {});
    when(() => cubit.close()).thenAnswer((_) async {});
    stub(cubit, state);
    await pumpUi(
      tester,
      PumpCaptureView(
        previewBuilder: (_, _) => const ColoredBox(color: Colors.black12),
      ),
      providers: [BlocProvider<PumpCaptureCubit>.value(value: cubit)],
      locale: locale,
      textScale: 1.3,
    );
  }

  group('over the camera (FR-090)', () {
    for (final locale in kLocales) {
      testWidgets('the message and the try replace the hint '
          '(${locale.languageCode})', (tester) async {
        await pumpDashboard(
          tester,
          const CaptureScanning(suspectedAttempt: 2),
          locale: locale,
          scale: 1.5,
        );
        expect(
          find.byKey(const ValueKey('suspected-photo-banner')),
          findsOneWidget,
        );
        expect(
          find.text(t(locale, 'fuel.capture.suspected_dashboard')),
          findsOneWidget,
        );
        expect(
          find.text(
            t(locale, 'fuel.capture.suspected_try', {'n': '2', 'max': '3'}),
          ),
          findsOneWidget,
        );
        expect(
          find.text(t(locale, 'fuel.capture.hint_dashboard')),
          findsNothing,
        );
        expectNoRawFuelKeys(tester);
        expectNoOverflow(tester);
      });
    }

    testWidgets('no message before any suspected photo', (tester) async {
      await pumpDashboard(tester, const CaptureScanning());
      expect(
        find.byKey(const ValueKey('suspected-photo-banner')),
        findsNothing,
      );
      expect(find.text(t(en, 'fuel.capture.hint_dashboard')), findsOneWidget);
    });

    testWidgets('the pump step says "pump display"', (tester) async {
      await pumpPump(tester, const CaptureScanning(suspectedAttempt: 1));
      expect(find.text(t(en, 'fuel.capture.suspected_pump')), findsOneWidget);
    });
  });

  group('the review (FR-092, PU-030)', () {
    CaptureLocked<DashboardReading> locked(
      DashboardReading r, {
      ReviewMark review = ReviewMark.none,
    }) => CaptureLocked<DashboardReading>(
      reading: r,
      evidence: testEvidence,
      gauge: GaugePosition.half,
      review: review,
    );

    for (final locale in kLocales) {
      testWidgets('a suspected photo: not "Data verified", not a live photo, '
          'and the owner review notice (${locale.languageCode})', (
        tester,
      ) async {
        await pumpDashboard(
          tester,
          locked(suspected, review: ReviewMark.pending),
          locale: locale,
        );
        expect(find.text(t(locale, 'fuel.capture.locked_title')), findsNothing);
        expect(
          find.text(t(locale, 'fuel.capture.check_title')),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            t(locale, 'fuel.capture.live_photo').split('{').first.trim(),
          ),
          findsNothing,
        );
        expect(
          find.textContaining(
            t(
              locale,
              'fuel.capture.suspected_photo_line',
            ).split('{').first.trim(),
          ),
          findsOneWidget,
        );
        await reveal(
          tester,
          find.byKey(const ValueKey('suspected-photo-notice')),
        );
        expect(find.text(t(locale, 'fuel.review.needs_owner')), findsOneWidget);
        expectNoRawFuelKeys(tester);
        expectNoOverflow(tester);
      });
    }

    testWidgets('a session already marked shows the same notice', (
      tester,
    ) async {
      await pumpDashboard(tester, locked(suspected, review: ReviewMark.marked));
      await reveal(
        tester,
        find.byKey(const ValueKey('suspected-photo-notice')),
      );
      expect(find.text(t(en, 'fuel.review.needs_owner')), findsOneWidget);
    });

    testWidgets("the driver's own car: no review, but still not verified", (
      tester,
    ) async {
      await pumpDashboard(tester, locked(suspected));
      expect(find.text(t(en, 'fuel.capture.locked_title')), findsNothing);
      await reveal(
        tester,
        find.byKey(const ValueKey('suspected-photo-notice')),
      );
      expect(find.text(t(en, 'fuel.review.own_car_suspected')), findsOneWidget);
      expect(find.text(t(en, 'fuel.review.needs_owner')), findsNothing);
    });

    testWidgets('a clean photo stays "Data verified" with no notice', (
      tester,
    ) async {
      await pumpDashboard(
        tester,
        locked(const DashboardReading(odometerKm: 84210, dteKm: 420)),
      );
      expect(find.text(t(en, 'fuel.capture.locked_title')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('suspected-photo-notice')),
        findsNothing,
      );
    });

    testWidgets('step 3 shows the notice on its recap', (tester) async {
      await pumpDashboard(
        tester,
        locked(suspected, review: ReviewMark.marked),
        mode: DashboardCaptureMode.after,
      );
      await reveal(
        tester,
        find.byKey(const ValueKey('suspected-photo-notice')),
      );
      expect(find.text(t(en, 'fuel.review.needs_owner')), findsOneWidget);
    });

    testWidgets('the pump review shows the notice', (tester) async {
      await pumpPump(
        tester,
        CaptureLocked<PumpReading>(
          reading: const PumpReading(
            litersMl: 44720,
            litersDecimals: 2,
            unitPriceMilli: 2330,
            totalHalalas: 10420,
            photoSuspected: true,
          ),
          evidence: testEvidence,
          carFuelType: FuelType.gasoline95,
          review: ReviewMark.pending,
        ),
      );
      await reveal(
        tester,
        find.byKey(const ValueKey('suspected-photo-notice')),
      );
      expect(find.text(t(en, 'fuel.review.needs_owner')), findsOneWidget);
    });
  });
}
