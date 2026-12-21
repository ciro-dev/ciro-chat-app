import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_estimate.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_to_ask_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/session/fuel_to_ask_view.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/fuel_assets.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/fuel_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fuel_ui_test_helpers.dart';

class _MockAsk extends MockCubit<FuelToAskState> implements FuelToAskCubit {}

void main() {
  setUpAll(initUiTests);

  late _MockAsk cubit;
  setUp(() {
    cubit = _MockAsk();
    when(
      () => cubit.load(
        any(),
        capacityMl: any(named: 'capacityMl'),
        levelBeforeMl: any(named: 'levelBeforeMl'),
      ),
    ).thenAnswer((_) async {});
    when(() => cubit.close()).thenAnswer((_) async {});
  });

  Future<void> pump(
    WidgetTester tester,
    FuelToAskState state, {
    Locale locale = const Locale('en'),
    VoidCallback? onContinue,
  }) async {
    stub(cubit, state);
    await pumpUi(
      tester,
      Scaffold(
        body: FuelToAskView(
          fuelType: FuelType.gasoline95,
          capacityMl: 60000,
          levelBeforeMl: 15000,
          onContinue: onContinue ?? () {},
        ),
      ),
      providers: [BlocProvider<FuelToAskCubit>.value(value: cubit)],
      locale: locale,
      textScale: 2,
    );
  }

  final ready = FuelToAskReady(
    priceMilli: 2330,
    updatedAt: DateTime.utc(2026, 5, 1, 9),
  );

  for (final locale in kLocales) {
    testWidgets('fuel type and price show (${locale.languageCode})', (
      tester,
    ) async {
      await pump(tester, ready, locale: locale);
      expect(find.byKey(const ValueKey('ask-title')), findsOneWidget);
      // 2.33 SAR with two decimals (digits may be Arabic-Indic in ar).
      final shown = find.byWidgetPredicate(
        (w) =>
            w is RichText &&
            (w.text.toPlainText().contains('2.33') ||
                w.text.toPlainText().contains('٢٫٣٣') ||
                w.text.toPlainText().contains('٢.٣٣')),
      );
      expect(shown, findsWidgets);
      expectNoRawFuelKeys(tester);
      expectNoOverflow(tester);
      expectDirection(tester, locale);
    });
  }

  testWidgets('Continue opens the pump camera', (tester) async {
    var n = 0;
    await pump(tester, ready, onContinue: () => n++);
    // At 2x text the page scrolls; the button sits at its foot.
    await tester.ensureVisible(find.byKey(const ValueKey('continue')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('continue')));
    expect(n, 1);
  });

  testWidgets('prices unavailable → an error with Retry', (tester) async {
    await pump(tester, const FuelToAskError(FuelErrorCode.pricesUnavailable));
    expect(
      find.text(tr(const Locale('en'), 'fuel.errors.pricesUnavailable')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('retry-price')));
    // The retry keeps the tank and the level, for the estimate.
    verify(
      () => cubit.load(
        FuelType.gasoline95,
        capacityMl: 60000,
        levelBeforeMl: 15000,
      ),
    ).called(1);
  });

  group('the prototype fueling screen (PU-040, PU-041)', () {
    String en(String key) => tr(const Locale('en'), key);
    final withEstimate = FuelToAskReady(
      priceMilli: 2330,
      updatedAt: DateTime.utc(2026, 5, 1, 9),
      estimate: const FuelEstimate(expectedMl: 45000, amountHalalas: 10485),
    );

    testWidgets('the estimate rows show when known', (tester) async {
      await pump(tester, withEstimate);
      expect(find.text(en('fuel.session.expected_quantity')), findsOneWidget);
      expect(find.text(en('fuel.session.approx_amount')), findsOneWidget);
      expect(find.text('about 45 L'), findsOneWidget);
      expect(find.text('about 104.85 SAR'), findsOneWidget);
    });

    testWidgets('no estimate: only the price rows', (tester) async {
      await pump(tester, ready);
      expect(find.text(en('fuel.session.expected_quantity')), findsNothing);
      expect(find.text(en('fuel.session.approx_amount')), findsNothing);
      expect(find.text(en('fuel.session.fuel_to_ask_price')), findsOneWidget);
    });

    testWidgets('the badge, the banner and a 56 px button', (tester) async {
      await pump(tester, withEstimate);
      expect(findSvg(FuelAssets.greenFuel), findsOneWidget);
      expect(findSvg(FuelAssets.shield), findsOneWidget);
      expect(find.text(en('fuel.session.pay_tip')), findsOneWidget);
      final button = find.byKey(const ValueKey('continue'));
      expect(tester.getSize(button).height, FuelSizes.button);
      expect(
        find.descendant(
          of: button,
          matching: find.text(en('fuel.session.fuel_to_ask_continue')),
        ),
        findsOneWidget,
      );
    });

    testWidgets('Arabic with the estimate at 2x', (tester) async {
      await pump(tester, withEstimate, locale: const Locale('ar'));
      expectNoOverflow(tester);
      expectNoRawFuelKeys(tester);
    });
  });
}
