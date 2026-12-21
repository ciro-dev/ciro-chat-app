import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_transaction.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/person.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/transaction_item.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_transactions_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/history/fuel_transactions_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fake_transactions_repository.dart';
import '../fuel_ui_test_helpers.dart';

class _MockCubit extends MockCubit<FuelTransactionsState>
    implements FuelTransactionsCubit {}

void main() {
  setUpAll(() {
    initUiTests();
    dotenv.loadFromString(envString: 'API_URL=http://localhost');
  });

  late _MockCubit cubit;
  setUp(() {
    cubit = _MockCubit();
    when(() => cubit.close()).thenAnswer((_) async {});
    when(() => cubit.refresh()).thenAnswer((_) async {});
    when(() => cubit.clearAll()).thenReturn(null);
    when(() => cubit.setCar(any())).thenReturn(null);
    when(() => cubit.setDriver(any())).thenReturn(null);
    when(() => cubit.setMonth(any())).thenReturn(null);
    when(() => cubit.toggleStatuses(any())).thenReturn(null);
  });

  Future<void> pump(
    WidgetTester tester,
    FuelTransactionsState state, {
    Locale locale = const Locale('en'),
    double textScale = 2,
  }) async {
    stub(cubit, state);
    await pumpUi(
      tester,
      const FuelTransactionsPage(),
      providers: [BlocProvider<FuelTransactionsCubit>.value(value: cubit)],
      locale: locale,
      textScale: textScale,
      height: 2400,
      extraRoutes: {
        '/wallet/fuel/transactions/:id': (_) => const Text('detail-opened'),
      },
    );
  }

  final items = [
    item(t: tx(id: 't1')),
    item(
      t: tx(
        id: 't2',
        status: PaymentStatus.failed,
        reason: PaymentFailureReason.insufficientBalance,
        at: DateTime.utc(2026, 5, 9, 8),
      ),
    ),
    item(
      withNames: false,
      t: tx(id: 't3', status: PaymentStatus.pending),
    ),
  ];

  TransactionHistory history({List<TransactionItem>? shown}) =>
      TransactionHistory(
        items: shown ?? items,
        totalCount: items.length,
        cars: [aCar()],
        drivers: const [Person(id: 'd1', name: 'Sara')],
        months: [DateTime.utc(2026, 5)],
      );

  for (final locale in kLocales) {
    testWidgets('rows and filters in ${locale.languageCode}', (tester) async {
      await pump(
        tester,
        FuelTransactionsState(history: history(), loaded: true),
        locale: locale,
      );
      expect(find.byKey(const ValueKey('tx-tile-t1')), findsOneWidget);
      expect(find.byKey(const ValueKey('tx-tile-t2')), findsOneWidget);
      expect(find.byKey(const ValueKey('tx-tile-t3')), findsOneWidget);
      for (final k in [
        'filter-car',
        'filter-driver',
        'filter-month',
        'filter-status-paid',
        'filter-status-waiting',
        'filter-status-failed',
        'filter-status-canceled',
      ]) {
        expect(find.byKey(ValueKey(k)), findsOneWidget, reason: k);
      }
      // No filter: no "Clear all".
      expect(find.byKey(const ValueKey('clear-all')), findsNothing);
      expectNoRawFuelKeys(tester);
      expectNoOverflow(tester);
      expectDirection(tester, locale);
    });
  }

  testWidgets('a row shows car, driver, station, liters and status', (
    tester,
  ) async {
    await pump(
      tester,
      FuelTransactionsState(
        history: history(shown: [items.first]),
        loaded: true,
      ),
      textScale: 1,
    );
    expect(find.text('Toyota Camry'), findsOneWidget);
    expect(find.textContaining('Sara'), findsOneWidget);
    expect(find.textContaining('Ciro Station Olaya'), findsOneWidget);
    expect(find.textContaining('44.72'), findsOneWidget);
    expect(find.textContaining('104.20'), findsOneWidget);
    expect(find.byKey(const ValueKey('payment-completed')), findsOneWidget);
  });

  testWidgets('a row with no cached names still renders', (tester) async {
    await pump(
      tester,
      FuelTransactionsState(
        history: history(shown: [items.last]),
        loaded: true,
      ),
      textScale: 1,
    );
    expect(find.text('A car'), findsOneWidget);
    expect(find.textContaining('A driver'), findsOneWidget);
    expect(find.byKey(const ValueKey('payment-pending')), findsOneWidget);
  });

  testWidgets('tapping a row opens its detail', (tester) async {
    await pump(
      tester,
      FuelTransactionsState(history: history(), loaded: true),
      textScale: 1,
    );
    await tester.tap(find.byKey(const ValueKey('tx-tile-t2')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('detail-opened'), findsOneWidget);
  });

  testWidgets('status chips and Clear all call the cubit', (tester) async {
    await pump(
      tester,
      FuelTransactionsState(
        history: history(),
        loaded: true,
        filter: const TransactionFilter(statuses: {PaymentStatus.failed}),
      ),
      textScale: 1,
    );
    await tester.tap(find.byKey(const ValueKey('filter-status-waiting')));
    verify(
      () => cubit.toggleStatuses({
        PaymentStatus.pending,
        PaymentStatus.processing,
      }),
    ).called(1);
    await tester.tap(find.byKey(const ValueKey('clear-all')));
    verify(() => cubit.clearAll()).called(1);
  });

  testWidgets('the car filter lists the cars and "All cars" removes it', (
    tester,
  ) async {
    await pump(
      tester,
      FuelTransactionsState(
        history: history(),
        loaded: true,
        filter: const TransactionFilter(carId: 'c1'),
      ),
      textScale: 1,
    );
    // The chip carries the car's name.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('filter-car')),
        matching: find.text('Toyota Camry'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('filter-car')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-all')));
    await tester.pumpAndSettle();
    verify(() => cubit.setCar(null)).called(1);

    await tester.tap(find.byKey(const ValueKey('filter-car')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-c1')));
    await tester.pumpAndSettle();
    verify(() => cubit.setCar('c1')).called(1);
  });

  testWidgets('dismissing the picker changes nothing', (tester) async {
    await pump(
      tester,
      FuelTransactionsState(history: history(), loaded: true),
      textScale: 1,
    );
    await tester.tap(find.byKey(const ValueKey('filter-driver')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    verifyNever(() => cubit.setDriver(any()));
  });

  testWidgets('the month picker lists the months with fuelings', (
    tester,
  ) async {
    await pump(
      tester,
      FuelTransactionsState(history: history(), loaded: true),
      textScale: 1,
    );
    await tester.tap(find.byKey(const ValueKey('filter-month')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('May 2026'));
    await tester.pumpAndSettle();
    verify(() => cubit.setMonth(DateTime.utc(2026, 5))).called(1);
  });

  testWidgets('empty history', (tester) async {
    await pump(tester, const FuelTransactionsState(loaded: true));
    expect(find.byKey(const ValueKey('history-empty')), findsOneWidget);
    expect(find.byKey(const ValueKey('history-no-match')), findsNothing);
    // Nothing to filter yet.
    expect(find.byKey(const ValueKey('filter-car')), findsNothing);
    expectNoRawFuelKeys(tester);
    expectNoOverflow(tester);
  });

  for (final locale in kLocales) {
    testWidgets('"no match" with Clear all in ${locale.languageCode}', (
      tester,
    ) async {
      await pump(
        tester,
        FuelTransactionsState(
          history: history(shown: const []),
          loaded: true,
          filter: const TransactionFilter(statuses: {PaymentStatus.canceled}),
        ),
        locale: locale,
      );
      expect(find.byKey(const ValueKey('history-no-match')), findsOneWidget);
      expect(find.byKey(const ValueKey('history-empty')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('no-match-clear')));
      verify(() => cubit.clearAll()).called(1);
      expectNoRawFuelKeys(tester);
      expectNoOverflow(tester);
    });
  }

  testWidgets('loading shows a spinner', (tester) async {
    await pump(tester, const FuelTransactionsState());
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('offline keeps the rows and says when they were updated', (
    tester,
  ) async {
    await pump(
      tester,
      FuelTransactionsState(
        history: history(),
        loaded: true,
        error: FuelErrorCode.offline,
        syncedAt: DateTime.now().subtract(const Duration(hours: 2)),
      ),
      textScale: 1,
    );
    expect(find.byKey(const ValueKey('history-last-updated')), findsOneWidget);
    expect(find.byKey(const ValueKey('tx-tile-t1')), findsOneWidget);
  });

  testWidgets('a failure with nothing cached shows Retry', (tester) async {
    await pump(
      tester,
      const FuelTransactionsState(loaded: true, error: FuelErrorCode.unknown),
      textScale: 1,
    );
    expect(find.byKey(const ValueKey('history-error')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('history-retry')));
    verify(() => cubit.refresh()).called(1);
  });

  testWidgets('raw backend text never reaches the screen', (tester) async {
    await pump(
      tester,
      const FuelTransactionsState(loaded: true, error: FuelErrorCode.forbidden),
      textScale: 1,
    );
    expect(find.textContaining('FUEL_'), findsNothing);
    expect(find.textContaining('Exception'), findsNothing);
  });
}
