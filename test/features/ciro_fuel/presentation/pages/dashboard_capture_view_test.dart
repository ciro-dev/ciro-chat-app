import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/value_mark.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/services/guide_box.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/capture_state.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/dashboard_capture_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/session/dashboard_capture_view.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/fuel_assets.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/fuel_style.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/guide_box_overlay.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/read_tips_sheet.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/sideways_layout.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/suspected_photo_banner.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/tap_to_focus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fuel_ui_test_helpers.dart';

class MockDashboardCubit extends MockCubit<CaptureState>
    implements DashboardCaptureCubit {}

final testEvidence = EvidencePhoto(
  filePath: '/nonexistent.jpg',
  ocrRaw: '',
  capturedAt: DateTime(2026, 1, 1),
);

MockDashboardCubit newDashboardCubit() {
  final cubit = MockDashboardCubit();
  registerFallbackValue(const Size(1, 1));
  registerFallbackValue(GaugePosition.half);
  when(() => cubit.start(any())).thenAnswer((_) async {});
  when(() => cubit.rescan()).thenAnswer((_) async {});
  when(() => cubit.submit()).thenAnswer((_) async {});
  when(() => cubit.retry()).thenAnswer((_) async {});
  when(() => cubit.onAppInactive()).thenAnswer((_) async {});
  when(() => cubit.onAppResumed()).thenAnswer((_) async {});
  when(() => cubit.toggleTorch()).thenAnswer((_) async {});
  when(() => cubit.toggleZoom()).thenAnswer((_) async {});
  registerFallbackValue(Offset.zero);
  when(() => cubit.focusAt(any())).thenAnswer((_) async {});
  when(() => cubit.pickGauge(any())).thenReturn(null);
  when(() => cubit.close()).thenAnswer((_) async {});
  return cubit;
}

void main() {
  setUpAll(initUiTests);

  late MockDashboardCubit cubit;
  setUp(() => cubit = newDashboardCubit());

  Future<void> pump(
    WidgetTester tester,
    CaptureState state, {
    Locale locale = const Locale('en'),
    double scale = 1,
    DashboardCaptureMode mode = DashboardCaptureMode.before,
    Car? car,
    bool gaugeReading = false,
    bool sideways = false,
    Size size = const Size(360, 1400),
  }) async {
    stub(cubit, state);
    await pumpUi(
      tester,
      DashboardCaptureView(
        mode: mode,
        car: car,
        gaugeReading: gaugeReading,
        sideways: sideways,
        capacityMl: 60000,
        previewBuilder: (_, __) => const ColoredBox(color: Colors.black12),
      ),
      providers: [BlocProvider<DashboardCaptureCubit>.value(value: cubit)],
      locale: locale,
      textScale: scale,
      width: size.width,
      height: size.height,
    );
  }

  // Step 1 asks for the tank gauge (API.md sends it with step 3), so the
  // usual locked state already has one picked.
  CaptureLocked<DashboardReading> locked({
    SubmitState submit = const SubmitIdle(),
    GaugePosition? gauge = GaugePosition.half,
  }) => CaptureLocked<DashboardReading>(
    reading: const DashboardReading(odometerKm: 84210, dteKm: 420),
    evidence: testEvidence,
    gauge: gauge,
    submit: submit,
  );

  testWidgets('scanning shows the odometer and D.T.E. chips', (tester) async {
    await pump(tester, const CaptureScanning());
    expect(
      find.text(tr(const Locale('en'), 'fuel.capture.field_odometer')),
      findsWidgets,
    );
    expect(
      find.text(tr(const Locale('en'), 'fuel.capture.field_dte')),
      findsWidgets,
    );
    expectNoRawFuelKeys(tester);
    expectNoTextInput(tester);
  });

  for (final locale in kLocales) {
    testWidgets(
      'locked shows read-only values with Rescan and Continue (${locale.languageCode})',
      (tester) async {
        await pump(tester, locked(), locale: locale, scale: 2);
        expect(find.textContaining('84'), findsWidgets);
        expect(find.byKey(const ValueKey('rescan')), findsOneWidget);
        expect(find.byKey(const ValueKey('continue')), findsOneWidget);
        expectNoTextInput(tester);
        expectNoRawFuelKeys(tester);
        expectNoOverflow(tester);
        // At 200 % the gauge row pushes the buttons below the fold.
        await tester.ensureVisible(find.byKey(const ValueKey('continue')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('continue')));
        verify(() => cubit.submit()).called(1);
        await tester.ensureVisible(find.byKey(const ValueKey('rescan')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('rescan')));
        verify(() => cubit.rescan()).called(1);
      },
    );
  }

  testWidgets('step 1 asks for the gauge and Continue waits for a pick', (
    tester,
  ) async {
    await pump(tester, locked(gauge: null));
    expect(
      find.text(tr(const Locale('en'), 'fuel.capture.gauge_title')),
      findsOneWidget,
    );
    for (final p in GaugePosition.values) {
      expect(find.byKey(ValueKey('gauge-${p.name}')), findsOneWidget);
    }
    final button = tester.widget<FilledButton>(
      find.byKey(const ValueKey('continue')),
    );
    expect(button.onPressed, isNull);
    await tester.ensureVisible(find.byKey(const ValueKey('gauge-quarter')));
    await tester.tap(find.byKey(const ValueKey('gauge-quarter')));
    verify(() => cubit.pickGauge(GaugePosition.quarter)).called(1);
  });

  testWidgets('a picked gauge shows the litres in a 60 L tank', (tester) async {
    await pump(tester, locked(gauge: GaugePosition.threeQuarters));
    expect(find.textContaining('45.000'), findsOneWidget);
  });

  testWidgets(
    'an offline send says it needs a connection and keeps the values',
    (tester) async {
      await pump(
        tester,
        locked(submit: const SubmitFailed(FuelErrorCode.offline)),
      );
      expect(
        find.text(tr(const Locale('en'), 'fuel.errors.offline')),
        findsOneWidget,
      );
      expect(find.textContaining('84'), findsWidgets);
      expect(find.byKey(const ValueKey('continue')), findsOneWidget);
      final button = tester.widget<FilledButton>(
        find.byKey(const ValueKey('continue')),
      );
      expect(button.onPressed, isNotNull);
    },
  );

  testWidgets('permission denied shows the camera message', (tester) async {
    await pump(tester, const CapturePermissionDenied(permanently: true));
    expect(
      find.text(tr(const Locale('en'), 'fuel.capture.permission_title')),
      findsOneWidget,
    );
    expect(
      find.text(tr(const Locale('en'), 'fuel.capture.open_settings')),
      findsOneWidget,
    );
    expectNoRawFuelKeys(tester);
  });

  testWidgets('tips show after one failed attempt', (tester) async {
    await pump(
      tester,
      const CaptureReadFailed(attempts: 1, canAskOwner: false),
    );
    expect(find.byKey(const ValueKey('rescan')), findsOneWidget);
    expect(find.byKey(const ValueKey('ask-owner')), findsNothing);
    expectNoRawFuelKeys(tester);
    await tester.tap(find.byKey(const ValueKey('rescan')));
    verify(() => cubit.rescan()).called(1);
  });

  group('the camera (PU-020–PU-024)', () {
    String en(String key) => tr(const Locale('en'), key);

    testWidgets('no shutter: the auto-read ring, the zoom and the tips', (
      tester,
    ) async {
      await pump(tester, const CaptureScanning());
      final ring = find.byKey(const ValueKey('auto-read'));
      expect(ring, findsOneWidget);
      expect(
        find.ancestor(of: ring, matching: find.byType(InkWell)),
        findsNothing,
        reason: 'the ring cannot be pressed (R-5)',
      );
      expect(find.byKey(const ValueKey('shutter')), findsNothing);
      expect(find.byKey(const ValueKey('tips-button')), findsOneWidget);
      expect(find.text(en('fuel.capture.auto_read')), findsOneWidget);
      expect(find.text(en('fuel.capture.hint_dashboard')), findsOneWidget);
    });

    testWidgets('the zoom toggle says 1× or 2× and calls the cubit', (
      tester,
    ) async {
      await pump(tester, const CaptureScanning());
      final zoom = find.byKey(const ValueKey('zoom-toggle'));
      expect(
        find.descendant(of: zoom, matching: find.text('1×')),
        findsOneWidget,
      );
      await tester.tap(zoom);
      verify(() => cubit.toggleZoom()).called(1);
      await pump(tester, const CaptureScanning(zoomed: true));
      expect(
        find.descendant(of: zoom, matching: find.text('2×')),
        findsOneWidget,
      );
    });

    testWidgets('step 1 chips: Ciro code, odometer, range; no gauge', (
      tester,
    ) async {
      await pump(tester, const CaptureScanning());
      for (final k in ['chip-ciro-code', 'chip-odometer', 'chip-dte']) {
        expect(find.byKey(ValueKey(k)), findsOneWidget, reason: k);
      }
      expect(find.text(en('fuel.capture.row_gauge')), findsNothing);
    });

    // 2026-12-19 iPhone test: the header sat mid-screen, over the odometer.
    testWidgets('the header stays at the top while scanning', (tester) async {
      await pump(tester, const CaptureScanning());
      final screen = tester.getSize(find.byType(DashboardCaptureView));
      final close = tester.getRect(find.byKey(const ValueKey('camera-close')));
      expect(close.top, lessThan(screen.height * 0.15));
      final title = tester.getRect(
        find.text(en('fuel.capture.dashboard_before_title')),
      );
      expect(title.bottom, lessThan(screen.height * 0.2));
    });

    testWidgets('step 3: its own hint, no Ciro code chip', (tester) async {
      await pump(
        tester,
        const CaptureScanning(),
        mode: DashboardCaptureMode.after,
      );
      expect(find.byKey(const ValueKey('chip-ciro-code')), findsNothing);
      expect(find.byKey(const ValueKey('chip-odometer')), findsOneWidget);
      expect(
        find.text(en('fuel.capture.hint_dashboard_after')),
        findsOneWidget,
      );
    });

    testWidgets('tips open the sheet for this step', (tester) async {
      await pump(tester, const CaptureScanning());
      await tester.tap(find.byKey(const ValueKey('tips-button')));
      await tester.pumpAndSettle();
      expect(find.text(en('fuel.tips.sheet_before')), findsOneWidget);
      expect(find.byKey(const ValueKey('tips-got-it')), findsOneWidget);
    });

    testWidgets('the torch uses the flash SVGs', (tester) async {
      await pump(tester, const CaptureScanning());
      expect(findSvg(FuelAssets.flashOff), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('torch')));
      verify(() => cubit.toggleTorch()).called(1);
    });

    for (final locale in kLocales) {
      testWidgets('scanning lays out in ${locale.languageCode} at 2x', (
        tester,
      ) async {
        await pump(tester, const CaptureScanning(), locale: locale, scale: 2);
        expectNoOverflow(tester);
        expectNoRawFuelKeys(tester);
      });
    }
  });

  group('text too small: move closer (R51)', () {
    String en(String key) => tr(const Locale('en'), key);

    testWidgets('at 1×, the hint says to move closer or tap 2×', (
      tester,
    ) async {
      await pump(tester, const CaptureScanning(textTooSmall: true));
      expect(find.text(en('fuel.capture.move_closer_zoom')), findsOneWidget);
      expect(find.text(en('fuel.capture.auto_read')), findsNothing);
      // The ring still says reading is automatic.
      expect(find.byKey(const ValueKey('auto-read')), findsOneWidget);
    });

    testWidgets('at 2× already, only to move closer', (tester) async {
      await pump(
        tester,
        const CaptureScanning(textTooSmall: true, zoomed: true),
      );
      expect(find.text(en('fuel.capture.move_closer')), findsOneWidget);
      expect(find.text(en('fuel.capture.move_closer_zoom')), findsNothing);
    });

    testWidgets('big enough: the usual hint', (tester) async {
      await pump(tester, const CaptureScanning());
      expect(find.text(en('fuel.capture.auto_read')), findsOneWidget);
      expect(find.text(en('fuel.capture.move_closer_zoom')), findsNothing);
    });

    testWidgets('screen readers hear it when it shows', (tester) async {
      await pump(tester, const CaptureScanning(textTooSmall: true));
      final node = tester.getSemantics(
        find.text(en('fuel.capture.move_closer_zoom')),
      );
      expect(node.getSemanticsData().flagsCollection.isLiveRegion, isTrue);
    });

    for (final locale in kLocales) {
      testWidgets('lays out in ${locale.languageCode} at 2x', (tester) async {
        await pump(
          tester,
          const CaptureScanning(textTooSmall: true),
          locale: locale,
          scale: 2,
        );
        expectNoOverflow(tester);
        expectNoRawFuelKeys(tester);
      });
    }
  });

  group('tap to focus (R52, PU-025)', () {
    testWidgets('a tap on the picture focuses there and shows the ring', (
      tester,
    ) async {
      await pump(tester, const CaptureScanning());
      final layer = find.byType(TapToFocus);
      expect(layer, findsOneWidget);
      expect(find.byType(FocusRing), findsNothing);
      // The test preview fills the screen, so the middle is (0.5, 0.5).
      await tester.tapAt(tester.getCenter(layer));
      await tester.pump();
      verify(() => cubit.focusAt(const Offset(0.5, 0.5))).called(1);
      expect(find.byType(FocusRing), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('the controls keep their taps', (tester) async {
      await pump(tester, const CaptureScanning());
      await tester.tap(find.byKey(const ValueKey('zoom-toggle')));
      await tester.pump();
      verify(() => cubit.toggleZoom()).called(1);
      verifyNever(() => cubit.focusAt(any()));
      expect(find.byType(FocusRing), findsNothing);
    });

    testWidgets('not while the tips show after a failed read', (tester) async {
      await pump(
        tester,
        const CaptureReadFailed(attempts: 1, canAskOwner: false),
      );
      expect(find.byType(TapToFocus), findsNothing);
    });
  });

  group('the fuel gauge read by the camera (FR-048, PU-021, PU-031)', () {
    String en(String key) => tr(const Locale('en'), key);
    CaptureLocked<DashboardReading> read(
      int eighths, {
      List<ValueMark>? marks,
    }) => CaptureLocked<DashboardReading>(
      reading: DashboardReading(
        odometerKm: 84210,
        dteKm: 420,
        gauge: GaugeLevel(eighths),
        marks: marks ?? const [],
      ),
      evidence: testEvidence,
    );

    testWidgets('on: step 1 has a gauge chip and the gauge hint', (
      tester,
    ) async {
      await pump(tester, const CaptureScanning(), gaugeReading: true);
      expect(find.byKey(const ValueKey('chip-fuelGauge')), findsOneWidget);
      expect(
        find.text(en('fuel.capture.hint_dashboard_gauge')),
        findsOneWidget,
      );
    });

    testWidgets('on: step 3 still has no gauge chip', (tester) async {
      await pump(
        tester,
        const CaptureScanning(),
        mode: DashboardCaptureMode.after,
        gaugeReading: true,
      );
      expect(find.byKey(const ValueKey('chip-fuelGauge')), findsNothing);
    });

    testWidgets('off: no gauge chip and the old hint', (tester) async {
      await pump(tester, const CaptureScanning());
      expect(find.byKey(const ValueKey('chip-fuelGauge')), findsNothing);
      expect(find.text(en('fuel.capture.hint_dashboard')), findsOneWidget);
    });

    testWidgets('a read gauge shows read-only with its liters; no pick, and '
        'Next works', (tester) async {
      await pump(tester, read(3), gaugeReading: true);
      expect(find.byKey(const ValueKey('gauge-read')), findsOneWidget);
      expect(find.textContaining('⅜'), findsOneWidget);
      expect(find.textContaining('22.500'), findsOneWidget);
      expect(find.text(en('fuel.capture.gauge_read_note')), findsOneWidget);
      for (final p in GaugePosition.values) {
        expect(find.byKey(ValueKey('gauge-${p.name}')), findsNothing);
      }
      final next = find.byKey(const ValueKey('continue'));
      expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
      expectNoTextInput(tester);
    });

    testWidgets('quarter levels keep the picker\'s words', (tester) async {
      await pump(tester, read(4), gaugeReading: true);
      expect(
        find.textContaining('${en('fuel.capture.gauge_half')} · 30.000'),
        findsOneWidget,
      );
    });

    testWidgets('the needle gets a label on the photo', (tester) async {
      await pump(
        tester,
        read(
          6,
          marks: [
            ValueMark.fromFractions(
              MarkedValue.fuelGauge,
              left: .5,
              top: .5,
              width: .1,
              height: .2,
            )!,
          ],
        ),
        gaugeReading: true,
      );
      expect(find.text(en('fuel.capture.gauge_three_quarters')), findsWidgets);
    });

    for (final locale in kLocales) {
      testWidgets('the read gauge lays out in ${locale.languageCode} at 2x', (
        tester,
      ) async {
        await pump(
          tester,
          read(5),
          gaugeReading: true,
          locale: locale,
          scale: 2,
        );
        expectNoOverflow(tester);
        expectNoRawFuelKeys(tester);
      });

      testWidgets('the gauge chip lays out in ${locale.languageCode} at 2x', (
        tester,
      ) async {
        await pump(
          tester,
          const CaptureScanning(),
          gaugeReading: true,
          locale: locale,
          scale: 2,
        );
        expectNoOverflow(tester);
        expectNoRawFuelKeys(tester);
      });
    }
  });

  group('the step 1 review (PU-030–PU-032)', () {
    String en(String key) => tr(const Locale('en'), key);
    final camry = Car(
      id: 'c1',
      ownerId: 'o1',
      relation: CarRelation.driver,
      brand: 'Toyota',
      model: 'Camry',
      licensePlate: 'ABC1234',
      vehicleCategory: VehicleCategory.sedan,
      updatedAt: DateTime(2026),
    );
    ValueMark mark(MarkedValue v, double left, double top) =>
        ValueMark.fromFractions(
          v,
          left: left,
          top: top,
          width: .2,
          height: .1,
        )!;

    CaptureLocked<DashboardReading> review({
      List<ValueMark> marks = const [],
      bool? matches,
      bool qrRead = false,
      GaugePosition? gauge = GaugePosition.half,
    }) => CaptureLocked<DashboardReading>(
      reading: DashboardReading(
        odometerKm: 84210,
        dteKm: 420,
        qrRead: qrRead,
        ciroCodeMatches: matches,
        marks: marks,
      ),
      evidence: testEvidence,
      gauge: gauge,
    );

    testWidgets('labels only for the values that have a mark', (tester) async {
      await pump(
        tester,
        review(
          marks: [
            mark(MarkedValue.odometer, .3, .4),
            mark(MarkedValue.ciroCode, .6, .6),
          ],
          matches: true,
        ),
        car: camry,
      );
      expect(find.byKey(const ValueKey('mark-odometer')), findsOneWidget);
      expect(find.byKey(const ValueKey('mark-ciroCode')), findsOneWidget);
      expect(find.byKey(const ValueKey('mark-dte')), findsNothing);
    });

    testWidgets('no marks, no labels; the values still show in the rows', (
      tester,
    ) async {
      await pump(tester, review(), car: camry);
      expect(find.byKey(const ValueKey('mark-odometer')), findsNothing);
      expect(find.textContaining('84,210'), findsOneWidget);
    });

    testWidgets('"Matches" only for a code known to match', (tester) async {
      await pump(tester, review(matches: true), car: camry);
      expect(find.textContaining(en('fuel.capture.matches')), findsOneWidget);
      await pump(tester, review(matches: false), car: camry);
      expect(find.textContaining(en('fuel.capture.matches')), findsNothing);
      expect(
        find.textContaining(en('fuel.capture.ciro_code_read')),
        findsOneWidget,
      );
      await pump(tester, review(qrRead: true), car: camry);
      expect(find.textContaining(en('fuel.capture.matches')), findsNothing);
      expect(
        find.textContaining(en('fuel.capture.ciro_code_read')),
        findsOneWidget,
      );
      await pump(tester, review(), car: camry);
      expect(
        find.textContaining(en('fuel.capture.ciro_code_read')),
        findsNothing,
      );
      expect(find.textContaining('Toyota Camry'), findsOneWidget);
    });

    testWidgets('the header, the gauge row and the two buttons', (
      tester,
    ) async {
      await pump(tester, review(gauge: null), car: camry);
      expect(find.text(en('fuel.capture.locked_title')), findsOneWidget);
      expect(find.text(en('fuel.capture.row_gauge')), findsOneWidget);
      final next = find.byKey(const ValueKey('continue'));
      final retake = find.byKey(const ValueKey('rescan'));
      expect(
        find.descendant(
          of: next,
          matching: find.text(en('fuel.capture.next_start_fueling')),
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
      expect(tester.widget<FilledButton>(next).onPressed, isNull);
    });

    for (final locale in kLocales) {
      testWidgets('the review lays out in ${locale.languageCode} at 2x', (
        tester,
      ) async {
        await pump(
          tester,
          review(marks: [mark(MarkedValue.odometer, .3, .4)], matches: true),
          car: camry,
          locale: locale,
          scale: 2,
        );
        expectNoOverflow(tester);
        expectNoRawFuelKeys(tester);
      });
    }
  });

  group('held sideways (R53, PU-026)', () {
    String en(String key) => tr(const Locale('en'), key);
    // A phone's portrait screen; the controls are laid out on 844 × 390.
    const phone = Size(390, 844);

    Future<void> pumpSideways(
      WidgetTester tester,
      CaptureState state, {
      Locale locale = const Locale('en'),
      double scale = 1,
      bool gaugeReading = false,
    }) => pump(
      tester,
      state,
      locale: locale,
      scale: scale,
      gaugeReading: gaugeReading,
      sideways: true,
      size: phone,
    );

    Finder outline() => find.byWidgetPredicate(
      (w) => w is CustomPaint && w.foregroundPainter is ClusterOutlinePainter,
    );

    testWidgets('the cluster outline and its hint', (tester) async {
      await pumpSideways(tester, const CaptureScanning());
      expect(outline(), findsOneWidget);
      final overlay = tester.widget<GuideBoxOverlay>(
        find.byType(GuideBoxOverlay),
      );
      expect(overlay.box, GuideBox.dashboardSideways);
      expect(
        find.ancestor(
          of: find.byType(GuideBoxOverlay),
          matching: find.byType(SidewaysLayout),
        ),
        findsOneWidget,
      );
      expect(
        find.text(en('fuel.capture.hint_dashboard_sideways')),
        findsOneWidget,
      );
      expect(find.text(en('fuel.capture.hint_dashboard')), findsNothing);
    });

    testWidgets('upright: no outline and the old hint', (tester) async {
      await pump(tester, const CaptureScanning());
      expect(outline(), findsNothing);
      expect(find.byType(SidewaysLayout), findsNothing);
      expect(find.text(en('fuel.capture.hint_dashboard')), findsOneWidget);
    });

    testWidgets('the same box with the gauge read, and its chip', (
      tester,
    ) async {
      await pumpSideways(tester, const CaptureScanning(), gaugeReading: true);
      final overlay = tester.widget<GuideBoxOverlay>(
        find.byType(GuideBoxOverlay),
      );
      expect(overlay.box, GuideBox.dashboardSideways);
      expect(find.byKey(const ValueKey('chip-fuelGauge')), findsOneWidget);
    });

    // Turned a quarter clockwise: the layout's top is the phone's right
    // edge, its right the phone's bottom, its bottom the phone's left.
    testWidgets('header up, controls at the phone\'s bottom, chips under '
        'the cluster', (tester) async {
      await pumpSideways(tester, const CaptureScanning());
      final close = tester.getCenter(
        find.byKey(const ValueKey('camera-close')),
      );
      expect(close.dx, greaterThan(phone.width * 0.8));
      expect(close.dy, lessThan(phone.height * 0.2));
      final ring = tester.getCenter(find.byKey(const ValueKey('auto-read')));
      expect(ring.dy, greaterThan(phone.height * 0.8));
      final chip = tester.getCenter(
        find.byKey(const ValueKey('chip-odometer')),
      );
      expect(chip.dx, lessThan(phone.width * 0.3));
    });

    testWidgets('the controls work', (tester) async {
      await pumpSideways(tester, const CaptureScanning());
      await tester.tap(find.byKey(const ValueKey('zoom-toggle')));
      verify(() => cubit.toggleZoom()).called(1);
      await tester.tap(find.byKey(const ValueKey('torch')));
      verify(() => cubit.toggleTorch()).called(1);
      verifyNever(() => cubit.focusAt(any()));
    });

    testWidgets('the tips open as a turned card, and close', (tester) async {
      await pumpSideways(tester, const CaptureScanning());
      await tester.tap(find.byKey(const ValueKey('tips-button')));
      await tester.pumpAndSettle();
      final info = find.byKey(const ValueKey('tips-info'));
      expect(info, findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(
        find.ancestor(of: info, matching: find.byType(SidewaysLayout)),
        findsOneWidget,
      );
      expect(find.text(en('fuel.tips.sheet_before')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tips-got-it')));
      await tester.pumpAndSettle();
      expect(info, findsNothing);
    });

    testWidgets('tap to focus works on the picture as the phone sees it', (
      tester,
    ) async {
      await pumpSideways(tester, const CaptureScanning());
      await tester.tapAt(Offset(phone.width * 0.6, phone.height * 0.45));
      await tester.pump();
      final point =
          verify(() => cubit.focusAt(captureAny())).captured.single as Offset;
      expect(point.dx, closeTo(0.6, 0.001));
      expect(point.dy, closeTo(0.45, 0.001));
      expect(find.byType(FocusRing), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('move closer replaces the hint', (tester) async {
      await pumpSideways(tester, const CaptureScanning(textTooSmall: true));
      expect(find.text(en('fuel.capture.move_closer_zoom')), findsOneWidget);
      expect(
        find.text(en('fuel.capture.hint_dashboard_sideways')),
        findsNothing,
      );
    });

    testWidgets('a suspected photo replaces the hint', (tester) async {
      await pumpSideways(tester, const CaptureScanning(suspectedAttempt: 1));
      expect(find.byType(SuspectedPhotoBanner), findsOneWidget);
      expect(
        find.text(en('fuel.capture.hint_dashboard_sideways')),
        findsNothing,
      );
    });

    testWidgets('a failed read shows the tips turned; rescan works', (
      tester,
    ) async {
      await pumpSideways(
        tester,
        const CaptureReadFailed(attempts: 1, canAskOwner: false),
      );
      final tips = find.byType(ReadTipsSheet);
      expect(tips, findsOneWidget);
      expect(
        find.ancestor(of: tips, matching: find.byType(SidewaysLayout)),
        findsOneWidget,
      );
      expect(find.byType(TapToFocus), findsNothing);
      await tester.tap(find.byKey(const ValueKey('rescan')));
      verify(() => cubit.rescan()).called(1);
    });

    testWidgets('can\'t read at 2×: Rescan stays in view; the tips scroll', (
      tester,
    ) async {
      await pumpSideways(
        tester,
        const CaptureReadFailed(attempts: 3, canAskOwner: true),
        scale: 2,
      );
      final rect = tester.getRect(find.byKey(const ValueKey('rescan')));
      final screen = Offset.zero & phone;
      expect(screen.contains(rect.topLeft), isTrue);
      expect(screen.contains(rect.bottomRight), isTrue);
      await tester.tap(find.byKey(const ValueKey('rescan')));
      verify(() => cubit.rescan()).called(1);
      expect(
        find.descendant(
          of: find.byType(ReadTipsSheet),
          matching: find.byType(SingleChildScrollView),
        ),
        findsOneWidget,
      );
    });

    testWidgets('while the camera starts: turn the phone', (tester) async {
      await pumpSideways(tester, const CaptureInitializing());
      expect(find.byKey(const ValueKey('turn-phone')), findsOneWidget);
      expect(find.text(en('fuel.capture.turn_phone')), findsOneWidget);
      expect(find.byType(SidewaysLayout), findsNothing);
      await pump(tester, const CaptureInitializing());
      expect(find.byKey(const ValueKey('turn-phone')), findsNothing);
    });

    for (final locale in kLocales) {
      for (final (name, state) in <(String, CaptureState)>[
        ('scanning', const CaptureScanning()),
        ('move closer', const CaptureScanning(textTooSmall: true)),
        ('suspected photo', const CaptureScanning(suspectedAttempt: 2)),
        (
          'can\'t read',
          const CaptureReadFailed(attempts: 3, canAskOwner: true),
        ),
        ('starting', const CaptureInitializing()),
      ]) {
        testWidgets('$name lays out in ${locale.languageCode} at 2x', (
          tester,
        ) async {
          await pumpSideways(
            tester,
            state,
            locale: locale,
            scale: 2,
            gaugeReading: true,
          );
          expectNoOverflow(tester);
          expectNoRawFuelKeys(tester);
        });
      }
    }
  });
}
