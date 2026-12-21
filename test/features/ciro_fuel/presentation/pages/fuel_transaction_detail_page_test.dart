import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_transaction.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_transaction_detail_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/history/evidence_viewer_page.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/history/fuel_transaction_detail_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../evidence_test_support.dart';
import '../fake_transactions_repository.dart';
import '../fuel_ui_test_helpers.dart';

class _MockCubit extends MockCubit<FuelTransactionDetailState>
    implements FuelTransactionDetailCubit {}

void main() {
  setUpAll(() {
    initUiTests();
    dotenv.loadFromString(envString: 'API_URL=http://localhost');
    useOfflineEvidenceCache();
  });

  late _MockCubit cubit;
  setUp(() {
    cubit = _MockCubit();
    when(() => cubit.close()).thenAnswer((_) async {});
    when(() => cubit.refresh()).thenAnswer((_) async {});
  });

  Future<void> pump(
    WidgetTester tester,
    FuelTransactionDetailState state, {
    Locale locale = const Locale('en'),
    double textScale = 2,
  }) async {
    stub(cubit, state);
    await pumpUi(
      tester,
      const FuelTransactionDetailPage(),
      providers: [BlocProvider<FuelTransactionDetailCubit>.value(value: cubit)],
      locale: locale,
      textScale: textScale,
      height: 3200,
    );
  }

  const all = {
    CaptureStep.dashboardBefore,
    CaptureStep.pump,
    CaptureStep.dashboardAfter,
  };

  FuelTransactionDetailState full({
    Set<CaptureStep> evidence = all,
    SessionReadings? readings,
    PaymentStatus status = PaymentStatus.completed,
    PaymentFailureReason? reason,
  }) => FuelTransactionDetailState(
    loaded: true,
    item: item(
      t: tx(
        status: status,
        reason: reason,
        detail: FuelTransactionDetail(
          unitPriceMilli: 2330,
          evidence: evidence,
          readings:
              readings ??
              const SessionReadings(
                before: DashboardReading(
                  odometerKm: 12000,
                  dteKm: 40,
                  ocrRaw: 'SECRET-OCR',
                ),
                after: DashboardReading(odometerKm: 12000, dteKm: 520),
              ),
        ),
      ),
    ),
  );

  for (final locale in kLocales) {
    testWidgets('every field and three photos in ${locale.languageCode}', (
      tester,
    ) async {
      await pump(tester, full(), locale: locale);
      expect(find.byKey(const ValueKey('detail-summary')), findsOneWidget);
      expect(find.textContaining('Toyota Camry'), findsOneWidget);
      expect(find.text('Sara'), findsOneWidget);
      expect(find.text('Ciro Station Olaya'), findsOneWidget);
      expect(find.textContaining('44.72'), findsOneWidget);
      expect(find.textContaining('104.20'), findsOneWidget);
      expect(find.textContaining('2.33'), findsOneWidget);
      expect(find.textContaining('12000'), findsWidgets);
      expect(find.textContaining('520'), findsOneWidget);
      for (final s in ['dashboardBefore', 'pump', 'dashboardAfter']) {
        expect(
          find.byKey(ValueKey('photo-open-$s')),
          findsOneWidget,
          reason: s,
        );
      }
      expect(find.byKey(const ValueKey('payment-completed')), findsOneWidget);
      expectNoRawFuelKeys(tester);
      expectNoOverflow(tester);
      expectDirection(tester, locale);
    });
  }

  testWidgets('ocrRaw is never shown', (tester) async {
    await pump(tester, full());
    expect(find.textContaining('SECRET-OCR'), findsNothing);
  });

  testWidgets('a photo opens the full-screen viewer with zoom', (tester) async {
    await pump(tester, full(), textScale: 1);
    await tester.ensureVisible(find.byKey(const ValueKey('photo-open-pump')));
    await tester.tap(find.byKey(const ValueKey('photo-open-pump')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final viewer = tester.widget<EvidenceViewerPage>(
      find.byType(EvidenceViewerPage),
    );
    expect(viewer.step, CaptureStep.pump);
    expect(viewer.verificationId, 'v-t1');
    expect(find.byKey(const ValueKey('evidence-zoom')), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    // The photo is the server's `GET /payment-verification/:id/images/pump`.
    expect(
      find.byKey(
        const ValueKey(
          'evidence-url:http://localhost/payment-verification/v-t1/images/pump',
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'a skipped dashboard photo and an owner-entered pump reading are labelled',
    (tester) async {
      await pump(
        tester,
        full(
          evidence: const {CaptureStep.dashboardAfter},
          readings: SessionReadings(
            beforeSkipped: true,
            pumpEnteredByOwner: true,
            skippedBeforeAt: DateTime.utc(2026, 5, 10, 7),
            pumpEnteredAt: DateTime.utc(2026, 5, 10, 8),
          ),
        ),
      );
      expect(
        find.byKey(const ValueKey('photo-note-dashboardBefore')),
        findsOneWidget,
      );
      expect(find.textContaining('skipped'), findsOneWidget);
      expect(find.byKey(const ValueKey('photo-note-pump')), findsOneWidget);
      expect(
        find.textContaining('entered the pump reading yourself'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('photo-open-pump')), findsNothing);
      expect(
        find.byKey(const ValueKey('photo-open-dashboardAfter')),
        findsOneWidget,
      );
    },
  );

  testWidgets('a step with no photo says so', (tester) async {
    await pump(tester, full(evidence: const {CaptureStep.pump}));
    expect(
      find.byKey(const ValueKey('photo-note-dashboardBefore')),
      findsOneWidget,
    );
    expect(find.text('No photo for this step.'), findsNWidgets(2));
  });

  testWidgets(
    'without the server detail the photos say they need a connection',
    (tester) async {
      await pump(
        tester,
        FuelTransactionDetailState(loaded: true, item: item()),
      );
      expect(find.byKey(const ValueKey('photos-unavailable')), findsOneWidget);
      expect(find.byKey(const ValueKey('detail-summary')), findsOneWidget);
      expect(find.byKey(const ValueKey('photo-open-pump')), findsNothing);
      // The money and names still show.
      expect(find.textContaining('104.20'), findsOneWidget);
      expectNoOverflow(tester);
    },
  );

  testWidgets('a failed payment shows its plain reason', (tester) async {
    await pump(
      tester,
      full(
        status: PaymentStatus.failed,
        reason: PaymentFailureReason.insufficientBalance,
      ),
    );
    expect(find.byKey(const ValueKey('payment-failed')), findsOneWidget);
    expect(find.byKey(const ValueKey('failure-reason')), findsOneWidget);
    expect(find.textContaining("didn't have enough money"), findsOneWidget);
  });

  testWidgets('a pending payment has no failure reason', (tester) async {
    await pump(tester, full(status: PaymentStatus.pending));
    expect(find.byKey(const ValueKey('payment-pending')), findsOneWidget);
    expect(find.byKey(const ValueKey('failure-reason')), findsNothing);
  });

  testWidgets('no odometer rows when there is no reading', (tester) async {
    await pump(tester, full(readings: SessionReadings.empty));
    expect(find.text('Odometer before'), findsNothing);
    expect(find.text('Range before'), findsNothing);
  });

  testWidgets('loading shows a spinner', (tester) async {
    await pump(tester, const FuelTransactionDetailState());
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('an error with nothing cached shows Retry', (tester) async {
    await pump(
      tester,
      const FuelTransactionDetailState(
        loaded: true,
        error: FuelErrorCode.forbidden,
      ),
      textScale: 1,
    );
    expect(find.text('You do not have permission to do that.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('detail-retry')));
    verify(() => cubit.refresh()).called(1);
  });
}
