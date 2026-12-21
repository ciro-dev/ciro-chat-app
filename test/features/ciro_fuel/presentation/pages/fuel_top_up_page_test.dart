import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_top_up_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/top_up/fuel_checkout_webview_page.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/top_up/fuel_top_up_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fuel_ui_test_helpers.dart';

class _MockTopUp extends MockCubit<FuelTopUpState> implements FuelTopUpCubit {}

void main() {
  setUpAll(initUiTests);

  late _MockTopUp cubit;
  setUp(() {
    cubit = _MockTopUp();
    when(() => cubit.close()).thenAnswer((_) async {});
    when(() => cubit.pay()).thenAnswer((_) async {});
    when(() => cubit.submitEmail(any())).thenAnswer((_) async {});
  });

  Future<void> pump(
    WidgetTester tester,
    FuelTopUpState state, {
    Locale locale = const Locale('en'),
  }) async {
    stub(cubit, state);
    await pumpUi(
      tester,
      const FuelTopUpPage(),
      providers: [BlocProvider<FuelTopUpCubit>.value(value: cubit)],
      locale: locale,
      textScale: 2,
      height: 2000,
    );
  }

  bool payEnabled(WidgetTester tester) =>
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('top-up-pay')))
          .onPressed !=
      null;

  for (final locale in kLocales) {
    testWidgets('amount screen in ${locale.languageCode}', (tester) async {
      await pump(
        tester,
        const FuelTopUpState(amountInput: '50'),
        locale: locale,
      );
      expect(find.byKey(const ValueKey('top-up-amount')), findsOneWidget);
      expect(find.text(tr(locale, 'fuel.top_up.limits')), findsOneWidget);
      expectNoRawFuelKeys(tester);
      expectNoOverflow(tester);
      expectDirection(tester, locale);
    });

    testWidgets('every end state in ${locale.languageCode}', (tester) async {
      for (final step in [
        TopUpStep.done,
        TopUpStep.failed,
        TopUpStep.stillPending,
        TopUpStep.confirming,
        TopUpStep.needsEmail,
      ]) {
        await pump(
          tester,
          FuelTopUpState(step: step, amountInput: '50'),
          locale: locale,
        );
        expectNoRawFuelKeys(tester);
        expectNoOverflow(tester);
      }
    });
  }

  testWidgets('the amount limits: Pay is off below 10 and above 10,000', (
    tester,
  ) async {
    for (final (amount, enabled) in [
      ('', false),
      ('9', false),
      ('10', true),
      ('10000', true),
      ('10001', false),
    ]) {
      await pump(tester, FuelTopUpState(amountInput: amount));
      expect(payEnabled(tester), enabled, reason: 'amount "$amount"');
    }
  });

  testWidgets('a bad amount makes the limits line red', (tester) async {
    await pump(tester, const FuelTopUpState(amountInput: '5'));
    final text = tester.widget<Text>(
      find.byKey(const ValueKey('top-up-limits')),
    );
    expect(text.style?.color, isNot(equals(const Color(0xFF666666))));
    expect(payEnabled(tester), isFalse);
  });

  testWidgets('the numpad types digits and Pay starts the checkout', (
    tester,
  ) async {
    when(() => cubit.typeDigit(any())).thenReturn(null);
    await pump(tester, const FuelTopUpState(amountInput: '50'));
    await tester.tap(find.text('7'));
    verify(() => cubit.typeDigit('7')).called(1);
    await tester.tap(find.byKey(const ValueKey('top-up-pay')));
    verify(() => cubit.pay()).called(1);
  });

  testWidgets('creating shows a disabled button', (tester) async {
    await pump(
      tester,
      const FuelTopUpState(step: TopUpStep.creating, amountInput: '50'),
    );
    expect(payEnabled(tester), isFalse);
    expect(
      find.text(tr(const Locale('en'), 'fuel.top_up.creating')),
      findsOneWidget,
    );
  });

  testWidgets('the email prompt sends the address', (tester) async {
    await pump(
      tester,
      const FuelTopUpState(step: TopUpStep.needsEmail, amountInput: '50'),
    );
    expect(
      find.text(tr(const Locale('en'), 'fuel.top_up.email_title')),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('top-up-email')),
      'me@example.com',
    );
    await tester.tap(find.byKey(const ValueKey('top-up-email-continue')));
    verify(() => cubit.submitEmail('me@example.com')).called(1);
  });

  testWidgets('an invalid email shows its message', (tester) async {
    await pump(
      tester,
      const FuelTopUpState(
        step: TopUpStep.needsEmail,
        amountInput: '50',
        emailInvalid: true,
      ),
    );
    expect(
      find.text(tr(const Locale('en'), 'fuel.top_up.email_invalid')),
      findsOneWidget,
    );
  });

  testWidgets('the still-pending message and Check again', (tester) async {
    when(() => cubit.checkAgain()).thenReturn(null);
    await pump(
      tester,
      const FuelTopUpState(step: TopUpStep.stillPending, amountInput: '50'),
    );
    expect(
      find.text(tr(const Locale('en'), 'fuel.top_up.pending_body')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('top-up-check-again')));
    verify(() => cubit.checkAgain()).called(1);
    expect(find.byKey(const ValueKey('top-up-close')), findsOneWidget);
  });

  testWidgets('done says how much was added', (tester) async {
    await pump(
      tester,
      const FuelTopUpState(step: TopUpStep.done, amountInput: '50'),
    );
    expect(
      find.text(tr(const Locale('en'), 'fuel.top_up.done_title')),
      findsOneWidget,
    );
    expect(find.textContaining('50'), findsWidgets);
  });

  testWidgets('failed offers Try again', (tester) async {
    when(() => cubit.retry()).thenReturn(null);
    await pump(
      tester,
      const FuelTopUpState(step: TopUpStep.failed, amountInput: '50'),
    );
    await tester.tap(find.byKey(const ValueKey('top-up-retry')));
    verify(() => cubit.retry()).called(1);
  });

  testWidgets(
    'an error shows its own text; a profile problem links to the profile',
    (tester) async {
      await pump(
        tester,
        const FuelTopUpState(
          amountInput: '50',
          error: FuelErrorCode.checkoutProfileIncomplete,
        ),
      );
      expect(
        find.text(
          tr(const Locale('en'), 'fuel.errors.checkoutProfileIncomplete'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('open-profile')), findsOneWidget);
    },
  );

  group('webview helpers', () {
    test('a return URL is matched by its prefix', () {
      const prefixes = [
        'https://app.ciro.test/pay/success',
        'https://app.ciro.test/pay/failure',
      ];
      expect(
        FuelCheckoutWebViewPage.isReturnUrl(
          'https://app.ciro.test/pay/success?id=1',
          prefixes,
        ),
        isTrue,
      );
      expect(
        FuelCheckoutWebViewPage.isReturnUrl(
          'https://pay.edfapay.com/x',
          prefixes,
        ),
        isFalse,
      );
      expect(
        FuelCheckoutWebViewPage.isReturnUrl('https://x', const []),
        isFalse,
      );
      expect(
        FuelCheckoutWebViewPage.isReturnUrl('https://x', const ['']),
        isFalse,
      );
    });

    test('only non-http links leave the app', () {
      bool ext(String u) => FuelCheckoutWebViewPage.isExternal(Uri.parse(u));
      expect(ext('https://pay.edfapay.com'), isFalse);
      expect(ext('http://pay.edfapay.com'), isFalse);
      expect(ext('about:blank'), isFalse);
      expect(ext('tel:+966500000000'), isTrue);
      expect(ext('mybank://pay'), isTrue);
    });
  });
}
