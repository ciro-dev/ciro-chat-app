import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/owner_review.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_session.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/fuel_session_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_result_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/session/fuel_result_view.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/fuel_assets.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/fuel_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fuel_ui_test_helpers.dart';

class _MockResult extends MockCubit<FuelResultState>
    implements FuelResultCubit {}

void main() {
  setUpAll(initUiTests);

  late _MockResult cubit;
  setUp(() {
    cubit = _MockResult();
    when(() => cubit.close()).thenAnswer((_) async {});
  });

  FuelSession session(
    SessionStatus status, {
    PaymentStatus? payment,
    PaymentFailureReason? reason,
    List<RejectionReason> rejections = const [],
    int? tankLevelMl,
    DateTime? completedAt,
    OwnerReview? ownerReview,
  }) => FuelSession(
    id: 'v1',
    carId: 'c1',
    driverId: 'd1',
    stationId: 'st1',
    status: status,
    fuelType: FuelType.gasoline95,
    litersMl: 44720,
    unitPriceMilli: 2330,
    totalHalalas: 10420,
    publishedPriceMilli: 2180,
    calculatedTotalHalalas: 9749,
    carFuelTypeSnapshot: FuelType.gasoline91,
    carTankCapacityMlSnapshot: 40000,
    tankLevelMl: tankLevelMl,
    rejectionReasons: rejections,
    ownerReview: ownerReview,
    payment: payment == null
        ? null
        : SessionPaymentRef(
            transactionId: 't1',
            status: payment,
            failureReason: reason,
            amountHalalas: 10420,
          ),
    createdAt: DateTime.utc(2026, 5, 1, 8),
    updatedAt: DateTime.utc(2026, 5, 1, 8, 5),
    completedAt: completedAt,
  );

  Future<void> pump(
    WidgetTester tester,
    FuelSession s, {
    Locale locale = const Locale('en'),
    bool offline = false,
    VoidCallback? onStartAgain,
    VoidCallback? onHome,
    double textScale = 1.3,
  }) async {
    stub(
      cubit,
      FuelResultState(
        started: StartedSession(session: s),
        offline: offline,
      ),
    );
    await pumpUi(
      tester,
      Scaffold(
        body: FuelResultView(
          onStartAgain: onStartAgain ?? () {},
          onHome: onHome ?? () {},
        ),
      ),
      providers: [BlocProvider<FuelResultCubit>.value(value: cubit)],
      locale: locale,
      textScale: textScale,
    );
  }

  for (final locale in kLocales) {
    group(locale.languageCode, () {
      for (final status in PaymentStatus.values) {
        testWidgets('accepted, payment $status shows its own label', (
          tester,
        ) async {
          await pump(
            tester,
            session(SessionStatus.accepted, payment: status),
            locale: locale,
          );
          // The pill: "Paid automatically" once completed, the plain label
          // otherwise (PU-082, FR-051).
          final completed = status == PaymentStatus.completed;
          final pill = find.byKey(ValueKey('payment-${status.name}'));
          expect(pill, findsOneWidget);
          expect(
            find.descendant(
              of: pill,
              matching: find.text(
                completed
                    ? tr(locale, 'fuel.result.paid_auto')
                    : tr(locale, 'fuel.payment_status.${status.name}'),
              ),
            ),
            findsOneWidget,
          );
          expect(
            find.text(tr(locale, 'fuel.payment_status.completed')),
            findsNothing,
          );
          // The card and the source row are not shown for a payment that
          // failed: nothing was charged (data-model §7.4).
          final failed =
              status == PaymentStatus.failed ||
              status == PaymentStatus.canceled;
          expect(
            find.byKey(const ValueKey('receipt-card')),
            failed ? findsNothing : findsOneWidget,
          );
          expect(
            find.text(tr(locale, 'fuel.result.owner_card')),
            failed ? findsNothing : findsOneWidget,
          );
          expectNoRawFuelKeys(tester);
          expectNoOverflow(tester);
        });
      }

      testWidgets('accepted shows liters at the server display rule', (
        tester,
      ) async {
        await pump(
          tester,
          session(SessionStatus.accepted, payment: PaymentStatus.pending),
          locale: locale,
        );
        expect(find.byKey(const ValueKey('result-liters')), findsOneWidget);
        expect(find.textContaining('44.72'), findsOneWidget);
        expect(find.byKey(const ValueKey('start-again')), findsNothing);
      });

      testWidgets('rejected lists all five reasons with their values', (
        tester,
      ) async {
        await pump(
          tester,
          session(SessionStatus.rejected, rejections: RejectionReason.values),
          locale: locale,
        );
        for (final r in RejectionReason.values) {
          expect(find.byKey(ValueKey('reason-${r.name}')), findsOneWidget);
        }
        expect(find.byKey(const ValueKey('no-payment')), findsOneWidget);
        expect(find.byKey(const ValueKey('start-again')), findsOneWidget);
        // The values the server returned are filled in.
        expect(find.textContaining('44.72'), findsWidgets);
        expect(find.textContaining('40'), findsWidgets);
        expect(find.textContaining('2.330'), findsNothing);
        expect(find.textContaining('2.33'), findsWidgets);
        expect(find.textContaining('2.18'), findsWidgets);
        expectNoRawFuelKeys(tester);
        expect(
          find.textContaining('{'),
          findsNothing,
          reason: 'a placeholder was left unfilled',
        );
        expectNoOverflow(tester);
        expectDirection(tester, locale);
      });

      // The reason is on the admin response only (API.md §10): the screen
      // names none.
      testWidgets('payment failed: no payment, start again, no reason', (
        tester,
      ) async {
        await pump(
          tester,
          session(
            SessionStatus.accepted,
            payment: PaymentStatus.failed,
            reason: PaymentFailureReason.insufficientBalance,
          ),
          locale: locale,
        );
        expect(find.byKey(const ValueKey('wallet-empty')), findsNothing);
        expect(find.byKey(const ValueKey('no-payment')), findsOneWidget);
        expect(find.byKey(const ValueKey('start-again')), findsOneWidget);
        expect(
          find.text(tr(locale, 'fuel.payment_status.completed')),
          findsNothing,
        );
        expectNoOverflow(tester);
      });

      testWidgets('manual review: waiting for the car owner', (tester) async {
        await pump(
          tester,
          session(SessionStatus.manualReviewPending),
          locale: locale,
        );
        expect(find.byKey(const ValueKey('awaiting-owner')), findsOneWidget);
        expect(
          find.text(tr(locale, 'fuel.result.awaiting_owner_title')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('start-again')), findsNothing);
        expect(find.byKey(const ValueKey('result-home')), findsOneWidget);
        expectNoRawFuelKeys(tester);
        expectNoOverflow(tester);
        expectDirection(tester, locale);
      });

      testWidgets('marked for a suspected photo: says why, not "you asked" '
          '(FR-093)', (tester) async {
        await pump(
          tester,
          session(
            SessionStatus.manualReviewPending,
            ownerReview: OwnerReview(
              requestedAt: DateTime(2026),
              reason: 'ciro:photo-suspected:pump',
            ),
          ),
          locale: locale,
        );
        expect(
          find.text(tr(locale, 'fuel.result.awaiting_owner_photo_body')),
          findsOneWidget,
        );
        expect(
          find.text(tr(locale, 'fuel.result.awaiting_owner_body')),
          findsNothing,
        );
        expectNoOverflow(tester);
      });

      testWidgets('the new rejection reasons read in full', (tester) async {
        await pump(
          tester,
          session(
            SessionStatus.rejected,
            rejections: [
              RejectionReason.litersExceedTankSpace,
              RejectionReason.manualReviewRejected,
            ],
            tankLevelMl: 30000,
          ),
          locale: locale,
        );
        expect(
          find.byKey(const ValueKey('reason-litersExceedTankSpace')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('reason-manualReviewRejected')),
          findsOneWidget,
        );
        expect(find.textContaining('{'), findsNothing);
        expectNoRawFuelKeys(tester);
        expectNoOverflow(tester);
      });
    });
  }

  testWidgets('no transaction yet → no "Paid", just the decision', (
    tester,
  ) async {
    await pump(tester, session(SessionStatus.accepted));
    expect(find.byKey(const ValueKey('payment-unknown')), findsOneWidget);
    expect(
      find.text(tr(const Locale('en'), 'fuel.payment_status.completed')),
      findsNothing,
    );
  });

  testWidgets('Start again calls back, and offline is noted', (tester) async {
    var n = 0;
    await pump(
      tester,
      session(
        SessionStatus.rejected,
        rejections: [RejectionReason.totalMismatch],
      ),
      offline: true,
      onStartAgain: () => n++,
    );
    expect(find.byKey(const ValueKey('result-offline')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('start-again')));
    await tester.tap(find.byKey(const ValueKey('start-again')));
    expect(n, 1);
  });

  group('the receipt (PU-080–PU-083)', () {
    const en = Locale('en');

    testWidgets('the static card: the amount, masked holder and number', (
      tester,
    ) async {
      await pump(
        tester,
        session(SessionStatus.accepted, payment: PaymentStatus.completed),
      );
      final card = find.byKey(const ValueKey('receipt-card'));
      expect(card, findsOneWidget);
      expect(
        find.descendant(of: card, matching: find.text('•••• ••••')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('•••• •••• •••• ••••')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: card,
          matching: find.text(tr(en, 'fuel.result.amount_paid')),
        ),
        findsOneWidget,
      );
      final amount = find.byKey(const ValueKey('receipt-amount'));
      expect(find.descendant(of: card, matching: amount), findsOneWidget);
      expect(tester.widget<Text>(amount).data, contains('104.20'));
      // The amount is the only number on the card: no holder name, no
      // card digits (PU-081).
      final withDigits = tester
          .widgetList<Text>(
            find.descendant(of: card, matching: find.byType(Text)),
          )
          .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
          .where((t) => RegExp(r'[0-9٠-٩]').hasMatch(t))
          .toList();
      expect(withDigits, [tester.widget<Text>(amount).data]);
      // The bank and mada marks appear only on this card.
      expect(
        find.descendant(of: card, matching: findSvg(FuelAssets.bankIcon)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: findSvg(FuelAssets.mada)),
        findsOneWidget,
      );
      expect(find.byType(CustomPaint), findsWidgets);
    });

    testWidgets('the amount is the payment\'s, else the session total', (
      tester,
    ) async {
      await pump(tester, session(SessionStatus.accepted));
      expect(find.byKey(const ValueKey('receipt-card')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('receipt-amount'))).data,
        contains('104.20'),
      );
    });

    final hidden = <String, FuelSession Function()>{
      'payment failed': () =>
          session(SessionStatus.accepted, payment: PaymentStatus.failed),
      'payment canceled': () =>
          session(SessionStatus.accepted, payment: PaymentStatus.canceled),
      'rejected': () => session(
        SessionStatus.rejected,
        rejections: [RejectionReason.totalMismatch],
      ),
      'expired': () => session(SessionStatus.expired),
      'waiting for the owner': () => session(SessionStatus.manualReviewPending),
    };
    hidden.forEach((name, make) {
      testWidgets('no card and no "Paid to the station" when $name', (
        tester,
      ) async {
        await pump(tester, make());
        expect(find.byKey(const ValueKey('receipt-card')), findsNothing);
        expect(find.text('•••• ••••'), findsNothing);
        expect(find.text(tr(en, 'fuel.result.paid_to_station')), findsNothing);
        expect(find.byKey(const ValueKey('result-home')), findsOneWidget);
        expectNoRawFuelKeys(tester);
      });
    });

    for (final status in [
      PaymentStatus.pending,
      PaymentStatus.processing,
      PaymentStatus.completed,
    ]) {
      testWidgets('"Paid to the station" only once completed ($status)', (
        tester,
      ) async {
        await pump(tester, session(SessionStatus.accepted, payment: status));
        final completed = status == PaymentStatus.completed;
        expect(
          find.text(tr(en, 'fuel.result.paid_to_station')),
          completed ? findsOneWidget : findsNothing,
        );
        expect(
          find.text(tr(en, 'fuel.result.completed_header')),
          completed ? findsOneWidget : findsNothing,
        );
        expect(
          find.text(tr(en, 'fuel.result.header')),
          completed ? findsNothing : findsOneWidget,
        );
      });
    }

    testWidgets('the rows use the prototype\'s wording', (tester) async {
      await pump(
        tester,
        session(SessionStatus.accepted, payment: PaymentStatus.completed),
      );
      for (final key in [
        'fuel.result.liters',
        'fuel.result.price_per_liter',
        'fuel.result.source',
        'fuel.result.owner_card',
        'fuel.result.authorization',
      ]) {
        expect(find.text(tr(en, key)), findsOneWidget, reason: key);
      }
      final auth = find.byKey(const ValueKey('result-amount'));
      expect(auth, findsOneWidget);
      expect(
        find.descendant(of: auth, matching: find.textContaining('104.20')),
        findsOneWidget,
      );
      // No row says which card was debited (PU-081).
      expect(find.textContaining('••••'), findsNWidgets(2));
      expect(find.text(tr(en, 'fuel.result.accepted_paid_from')), findsNothing);
    });

    testWidgets('the header gives today\'s time', (tester) async {
      await pump(
        tester,
        session(
          SessionStatus.accepted,
          payment: PaymentStatus.completed,
          completedAt: DateTime.now(),
        ),
      );
      final today = tr(en, 'fuel.result.today_at').split('{').first;
      expect(find.textContaining(today), findsOneWidget);
    });

    testWidgets('Close and Back to home both go home', (tester) async {
      var home = 0;
      await pump(
        tester,
        session(SessionStatus.accepted, payment: PaymentStatus.completed),
        onHome: () => home++,
        textScale: 1,
      );
      await tester.tap(find.byKey(const ValueKey('header-close')));
      expect(home, 1);
      final button = find.byKey(const ValueKey('result-home'));
      expect(
        find.descendant(of: button, matching: findSvg(FuelAssets.home)),
        findsOneWidget,
      );
      expect(tester.getSize(button).height, FuelSizes.button);
      await tester.tap(button);
      expect(home, 2);
    });

    testWidgets('Close goes home on a rejection too', (tester) async {
      var home = 0;
      await pump(
        tester,
        session(
          SessionStatus.rejected,
          rejections: [RejectionReason.totalMismatch],
        ),
        onHome: () => home++,
      );
      await tester.tap(find.byKey(const ValueKey('header-close')));
      expect(home, 1);
    });

    for (final locale in kLocales) {
      for (final status in [PaymentStatus.pending, PaymentStatus.completed]) {
        testWidgets('lays out in ${locale.languageCode} at 2x ($status)', (
          tester,
        ) async {
          await pump(
            tester,
            session(SessionStatus.accepted, payment: status),
            locale: locale,
            textScale: 2,
          );
          expect(find.byKey(const ValueKey('receipt-card')), findsOneWidget);
          expectNoRawFuelKeys(tester);
          expectNoOverflow(tester);
          expectDirection(tester, locale);
        });
      }
    }
  });

  testWidgets('the poll schedule never leaves a gap above 8 s (SC-009)', (
    tester,
  ) async {
    final c = FuelResultCubit(_NoRepo());
    expect(c.pollDelays.every((d) => d <= const Duration(seconds: 8)), isTrue);
    await c.close();
  });
}

class _NoRepo extends Mock implements FuelSessionRepository {}
