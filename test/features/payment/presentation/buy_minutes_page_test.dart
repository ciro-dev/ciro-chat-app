import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/routing/app_router.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/payment/domain/entities/minutes_package.dart';
import 'package:ciro_chat_app/features/payment/presentation/bloc/buy_minutes_cubit.dart';
import 'package:ciro_chat_app/features/payment/presentation/pages/buy_minutes_page.dart';
import 'package:ciro_chat_app/features/payment/presentation/widgets/buy_minutes_link.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../../family_allowance/presentation/ui_test_helpers.dart';
import '../minutes_shop_stub.dart';

class _MockBuy extends MockCubit<BuyMinutesState> implements BuyMinutesCubit {}

void main() {
  setUpAll(() async {
    await initUiTests();
    registerFallbackValue(kMinutesPackages.first);
  });

  late _MockBuy cubit;
  late StreamController<BuyMinutesState> states;

  setUp(() {
    cubit = _MockBuy();
    states = StreamController<BuyMinutesState>.broadcast();
    when(() => cubit.isClosed).thenReturn(false);
    when(() => cubit.buy()).thenAnswer((_) async {});
    when(() => cubit.load()).thenAnswer((_) async {});
  });
  tearDown(() => states.close());

  final choosing = BuyMinutesState(
    step: BuyMinutesStep.choosing,
    packages: kMinutesPackages,
    selected: kMinutesPackages[1],
    remainingSeconds: 0,
  );

  /// Opens the page over a first one, as in the app.
  Future<void> pump(
    WidgetTester tester,
    BuyMinutesState state, {
    Locale locale = const Locale('en'),
    BuyMinutesFrom from = BuyMinutesFrom.profile,
    double textScale = 2,
  }) async {
    whenListen(cubit, states.stream, initialState: state);
    await pumpUi(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => context.push(AppRouterName.buyMinutes),
          child: const Text('open'),
        ),
      ),
      scaffold: true,
      locale: locale,
      textScale: textScale,
      height: 1500,
      extraRoutes: {
        AppRouterName.home: (_) => const Text('chats'),
        AppRouterName.talkTranslate: (_) => const Text('talk'),
        AppRouterName.buyMinutes: (_) => BlocProvider<BuyMinutesCubit>.value(
          value: cubit,
          child: BuyMinutesPage(from: from),
        ),
      },
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Finder text(
    Locale locale,
    String key, [
    Map<String, String> args = const {},
  ]) => find.text(tr(locale, 'buy_minutes.$key', args: args));

  void expectNoRawBuyKeys(WidgetTester tester) {
    for (final t in tester.widgetList<Text>(find.byType(Text))) {
      expect(t.data ?? '', isNot(contains('buy_minutes.')));
      expect(t.data ?? '', isNot(contains('translation_minutes')));
      expect(t.data ?? '', isNot(contains('{')));
    }
  }

  for (final locale in kLocales) {
    String minutes(int n) =>
        tr(locale, 'translation_minutes.other', args: {'n': '$n'});

    group('$locale', () {
      testWidgets('the packages, with the prices of the server', (
        tester,
      ) async {
        await pump(tester, choosing, locale: locale);
        for (final n in [60, 180, 600]) {
          expect(find.text(minutes(n)), findsOneWidget);
        }
        if (locale.languageCode == 'en') {
          expect(find.text('49.50 SAR'), findsOneWidget);
          expect(find.text('1,299.00 SAR'), findsOneWidget);
        }
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('minutes-balance')))
              .textSpan!
              .toPlainText(),
          minutes(0),
        );
        expect(text(locale, 'buy', {'minutes': minutes(180)}), findsOneWidget);
        expectNoRawBuyKeys(tester);
        expectNoOverflow(tester);
        expectDirection(tester, locale);

        await tester.tap(find.text(minutes(600)));
        verify(() => cubit.select(kMinutesPackages[2])).called(1);
        await tester.tap(find.byKey(const ValueKey('buy-minutes')));
        verify(() => cubit.buy()).called(1);
      });

      for (final (step, title) in [
        (BuyMinutesStep.confirming, 'confirming_title'),
        (BuyMinutesStep.stillPending, 'pending_title'),
        (BuyMinutesStep.failed, 'failed_title'),
      ]) {
        testWidgets('$step', (tester) async {
          await pump(tester, choosing.to(step), locale: locale);
          expect(text(locale, title), findsOneWidget);
          expectNoRawBuyKeys(tester);
          expectNoOverflow(tester);
          expectDirection(tester, locale);
        });
      }

      testWidgets('done shows what was added and the new balance', (
        tester,
      ) async {
        await pump(
          tester,
          choosing.to(BuyMinutesStep.done, remainingSeconds: 192 * 60),
          locale: locale,
        );
        expect(
          text(locale, 'done_title', {'minutes': minutes(180)}),
          findsOneWidget,
        );
        expect(
          text(locale, 'done_body', {'minutes': minutes(192)}),
          findsOneWidget,
        );
        expectNoOverflow(tester);
      });

      testWidgets('a new price is bought only after the user agrees', (
        tester,
      ) async {
        const renewed = MinutesPackage(
          packageId: 'p180',
          minutes: 180,
          priceHalalas: 5500,
        );
        await pump(
          tester,
          choosing.to(BuyMinutesStep.starting),
          locale: locale,
        );
        final asked = choosing.to(
          BuyMinutesStep.priceChanged,
          selected: renewed,
        );
        states.add(asked);
        await tester.pumpAndSettle();
        expect(text(locale, 'price_changed_title'), findsOneWidget);
        if (locale.languageCode == 'en') {
          expect(find.text('55.00 SAR'), findsOneWidget);
        }
        expectNoOverflow(tester);
        verifyNever(() => cubit.buy());

        await tester.tap(text(locale, 'price_changed_accept'));
        await tester.pumpAndSettle();
        verify(() => cubit.buy()).called(1);
        verifyNever(() => cubit.refuseNewPrice());
      });
    });
  }

  const en = Locale('en');

  testWidgets('closing the new price buys nothing', (tester) async {
    await pump(tester, choosing.to(BuyMinutesStep.starting));
    states.add(choosing.to(BuyMinutesStep.priceChanged));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    verify(() => cubit.refuseNewPrice()).called(1);
    verifyNever(() => cubit.buy());
  });

  testWidgets('the button is off while a purchase starts', (tester) async {
    await pump(tester, choosing.to(BuyMinutesStep.starting));
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('buy-minutes')))
          .onPressed,
      isNull,
    );
  });

  testWidgets('says when nothing is for sale', (tester) async {
    await pump(
      tester,
      const BuyMinutesState(step: BuyMinutesStep.choosing, remainingSeconds: 0),
    );
    expect(text(en, 'none'), findsOneWidget);
    expect(find.byKey(const ValueKey('buy-minutes')), findsNothing);
  });

  testWidgets('a failed load can be tried again', (tester) async {
    await pump(
      tester,
      const BuyMinutesState(
        step: BuyMinutesStep.loadFailed,
        error: FuelErrorCode.offline,
      ),
    );
    expect(find.text(tr(en, 'fuel.errors.offline')), findsOneWidget);
    await tester.tap(text(en, 'try_again'));
    verify(() => cubit.load()).called(1);
  });

  testWidgets('after buying in a call, the way back is the call', (
    tester,
  ) async {
    await pump(
      tester,
      choosing.to(BuyMinutesStep.done),
      from: BuyMinutesFrom.call,
    );
    expect(text(en, 'back_to_chats'), findsNothing);
    await tester.tap(text(en, 'back_to_call'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('from the profile, the way back is the chats', (tester) async {
    await pump(tester, choosing.to(BuyMinutesStep.done));
    await tester.tap(text(en, 'back_to_chats'));
    await tester.pumpAndSettle();
    expect(find.text('chats'), findsOneWidget);
  });

  testWidgets('from the profile, the new minutes can be used at once', (
    tester,
  ) async {
    await pump(tester, choosing.to(BuyMinutesStep.done));
    await tester.tap(text(en, 'start_translating'));
    await tester.pumpAndSettle();
    expect(find.text('talk'), findsOneWidget);
  });

  testWidgets('from talk and translate, it goes back to the conversation', (
    tester,
  ) async {
    await pump(
      tester,
      choosing.to(BuyMinutesStep.done),
      from: BuyMinutesFrom.talkTranslate,
    );
    await tester.tap(text(en, 'start_translating'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    expect(find.text('talk'), findsNothing);
  });

  for (final locale in kLocales) {
    testWidgets("an iPhone shows Apple's price in $locale", (tester) async {
      final package = kMinutesPackages[1].soldFor(r'$12.99');
      await pump(
        tester,
        BuyMinutesState(
          step: BuyMinutesStep.choosing,
          packages: [package],
          selected: package,
        ),
        locale: locale,
      );
      expect(find.text(r'$12.99'), findsOneWidget);
      expect(find.textContaining('49.5'), findsNothing);
      expectNoOverflow(tester);
    });

    testWidgets('says what an Apple purchase waits for in $locale', (
      tester,
    ) async {
      await pump(
        tester,
        choosing.to(BuyMinutesStep.waitingForApproval),
        locale: locale,
      );
      expect(text(locale, 'approval_title'), findsOneWidget);
      expect(text(locale, 'approval_body'), findsOneWidget);
      expect(text(locale, 'check_again'), findsNothing);
      expectNoOverflow(tester);
      states.add(choosing.to(BuyMinutesStep.onTheWay));
      await tester.pump();
      await tester.pump();
      expect(text(locale, 'on_the_way_title'), findsOneWidget);
      expect(text(locale, 'on_the_way_body'), findsOneWidget);
      when(cubit.checkAgain).thenAnswer((_) async {});
      await tester.tap(text(locale, 'check_again'));
      verify(cubit.checkAgain).called(1);
      expectNoOverflow(tester);
    });
  }
}
