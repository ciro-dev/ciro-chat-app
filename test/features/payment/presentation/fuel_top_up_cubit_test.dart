import 'package:ciro_chat_app/features/payment/domain/entities/payment.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/payment/domain/entities/top_up.dart';
import 'package:ciro_chat_app/features/payment/domain/repositories/top_up_repository.dart';
import 'package:ciro_chat_app/features/payment/presentation/bloc/fuel_top_up_cubit.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/repositories/allowance_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class _TopUps extends Mock implements TopUpRepository {}

class _Wallet extends Mock implements AllowanceRepository {}

void main() {
  late _TopUps repo;
  late _Wallet wallet;
  late FuelTopUpCubit cubit;
  var keyCounter = 0;

  TopUpCheckout checkout(
    CheckoutStatus s, {
    String? redirect = 'https://pay.edfapay.com/x',
  }) => TopUpCheckout(
    paymentId: 'p1',
    orderId: 'o1',
    amountHalalas: 5000,
    status: s,
    redirectUrl: redirect == null ? null : Uri.parse(redirect),
  );

  setUp(() {
    keyCounter = 0;
    repo = _TopUps();
    wallet = _Wallet();
    when(() => repo.newKey()).thenAnswer((_) => 'key-${++keyCounter}');
    when(() => wallet.refreshMyWallet()).thenAnswer(
      (_) async =>
          right(ParentWallet(accountId: 'a', balance: const Money(1000))),
    );
    cubit = FuelTopUpCubit(repo, wallet);
    cubit.flow
      ..pollDelays = const [Duration(milliseconds: 5)]
      ..confirmFor = const Duration(milliseconds: 300);
  });
  tearDown(() => cubit.close());

  Either<FuelFailure, TopUpCheckout> good(TopUpCheckout c) => right(c);
  Either<FuelFailure, TopUpCheckout> bad(FuelFailure f) => left(f);

  void typeAmount(String digits) => digits.split('').forEach(cubit.typeDigit);

  void stubCheckout(
    Future<Either<FuelFailure, TopUpCheckout>> Function() answer,
  ) {
    when(
      () => repo.checkout(
        amountHalalas: any(named: 'amountHalalas'),
        idempotencyKey: any(named: 'idempotencyKey'),
        email: any(named: 'email'),
      ),
    ).thenAnswer((_) => answer());
  }

  group('amount', () {
    test('digits build the amount, backspace removes one', () {
      typeAmount('125');
      expect(cubit.state.amountInput, '125');
      cubit.backspace();
      expect(cubit.state.amountInput, '12');
      cubit.backspace();
      cubit.backspace();
      cubit.backspace();
      expect(cubit.state.amountInput, '');
    });

    test('a leading zero is replaced and the amount has at most 5 digits', () {
      typeAmount('0');
      cubit.typeDigit('7');
      expect(cubit.state.amountInput, '7');
      typeAmount('99999999');
      expect(cubit.state.amountInput.length, 5);
    });

    test('valid from 10 to 10,000 SAR', () {
      for (final (input, valid) in [
        ('9', false),
        ('10', true),
        ('10000', true),
        ('10001', false),
        ('', false),
      ]) {
        final c = FuelTopUpCubit(repo, wallet);
        input.split('').forEach(c.typeDigit);
        expect(c.state.amountValid, valid, reason: input);
        c.close();
      }
    });

    test('Pay with an invalid amount does nothing', () async {
      typeAmount('5');
      await cubit.pay();
      verifyNever(() => repo.newKey());
      expect(cubit.state.step, TopUpStep.amount);
    });

    test('halalas are SAR × 100', () {
      typeAmount('50');
      expect(cubit.state.amountHalalas, 5000);
    });
  });

  group('checkout', () {
    test('an https edfapay.com redirect opens the payment page', () async {
      stubCheckout(() async => good(checkout(CheckoutStatus.pending)));
      typeAmount('50');
      await cubit.pay();
      expect(cubit.state.step, TopUpStep.paying);
      expect(cubit.state.redirectUrl, Uri.parse('https://pay.edfapay.com/x'));
    });

    test('any other redirect is never opened', () async {
      for (final url in [
        'http://pay.edfapay.com/x',
        'https://evil.test/x',
        null,
      ]) {
        stubCheckout(
          () async => good(checkout(CheckoutStatus.pending, redirect: url)),
        );
        final c = FuelTopUpCubit(repo, wallet)
          ..typeDigit('5')
          ..typeDigit('0');
        await c.pay();
        expect(c.state.step, TopUpStep.amount, reason: '$url');
        expect(c.state.error, FuelErrorCode.checkoutUnavailable);
        expect(c.state.redirectUrl, isNull);
        await c.close();
      }
    });

    test('a double tap makes one checkout', () async {
      stubCheckout(() async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return good(checkout(CheckoutStatus.pending));
      });
      typeAmount('50');
      final first = cubit.pay();
      await cubit.pay();
      await first;
      verify(
        () => repo.checkout(
          amountHalalas: 5000,
          idempotencyKey: 'key-1',
          email: null,
        ),
      ).called(1);
    });

    test('the email retry keeps the key', () async {
      var n = 0;
      stubCheckout(
        () async => ++n == 1
            ? bad(const FuelFailure(FuelErrorCode.checkoutEmailRequired))
            : good(checkout(CheckoutStatus.pending)),
      );
      typeAmount('50');
      await cubit.pay();
      expect(cubit.state.step, TopUpStep.needsEmail);

      await cubit.submitEmail('not an email');
      expect(cubit.state.emailInvalid, isTrue);
      expect(cubit.state.step, TopUpStep.needsEmail);

      await cubit.submitEmail('me@example.com');
      expect(cubit.state.step, TopUpStep.paying);
      verify(() => repo.newKey()).called(1);
      verify(
        () => repo.checkout(
          amountHalalas: 5000,
          idempotencyKey: 'key-1',
          email: 'me@example.com',
        ),
      ).called(1);
    });

    test('a new amount gets a new key', () async {
      stubCheckout(() async => bad(const FuelFailure(FuelErrorCode.offline)));
      typeAmount('50');
      await cubit.pay();
      await cubit.pay();
      verify(() => repo.newKey()).called(1);
      cubit.backspace();
      cubit.typeDigit('1');
      await cubit.pay();
      verify(() => repo.newKey()).called(1);
    });

    test(
      'offline and other errors go back to the amount with the error',
      () async {
        stubCheckout(() async => bad(const FuelFailure(FuelErrorCode.offline)));
        typeAmount('50');
        await cubit.pay();
        expect(cubit.state.step, TopUpStep.amount);
        expect(cubit.state.error, FuelErrorCode.offline);
        expect(cubit.state.amountInput, '50', reason: 'the amount is kept');
      },
    );

    test('profile incomplete is shown, not asked for an email', () async {
      stubCheckout(
        () async =>
            bad(const FuelFailure(FuelErrorCode.checkoutProfileIncomplete)),
      );
      typeAmount('50');
      await cubit.pay();
      expect(cubit.state.step, TopUpStep.amount);
      expect(cubit.state.error, FuelErrorCode.checkoutProfileIncomplete);
    });

    test('an immediate completed refreshes the wallet and is done', () async {
      stubCheckout(
        () async => good(checkout(CheckoutStatus.completed, redirect: null)),
      );
      typeAmount('50');
      await cubit.pay();
      expect(cubit.state.step, TopUpStep.done);
      verify(() => wallet.refreshMyWallet()).called(1);
    });

    test('an immediate failed is failed', () async {
      stubCheckout(
        () async => good(checkout(CheckoutStatus.failed, redirect: null)),
      );
      typeAmount('50');
      await cubit.pay();
      expect(cubit.state.step, TopUpStep.failed);
    });
  });

  group('502 uncertain', () {
    test('goes to confirming and polls the payment', () async {
      stubCheckout(
        () async => bad(
          const FuelFailure(FuelErrorCode.checkoutUncertain, paymentId: 'p9'),
        ),
      );
      when(() => repo.status('p9')).thenAnswer(
        (_) async => good(checkout(CheckoutStatus.completed, redirect: null)),
      );
      typeAmount('50');
      await cubit.pay();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      verify(() => repo.status('p9')).called(greaterThanOrEqualTo(1));
      expect(cubit.state.step, TopUpStep.done);
      verify(() => wallet.refreshMyWallet()).called(1);
    });

    test('without a payment id it is just an error', () async {
      stubCheckout(
        () async => bad(const FuelFailure(FuelErrorCode.checkoutUncertain)),
      );
      typeAmount('50');
      await cubit.pay();
      expect(cubit.state.step, TopUpStep.amount);
      expect(cubit.state.error, FuelErrorCode.checkoutUncertain);
    });
  });

  group('after the payment page', () {
    Future<void> openPage() async {
      stubCheckout(() async => good(checkout(CheckoutStatus.pending)));
      typeAmount('50');
      await cubit.pay();
    }

    test(
      'the return URL goes to confirming, then completed refreshes the wallet',
      () async {
        await openPage();
        var calls = 0;
        when(() => repo.status('p1')).thenAnswer(
          (_) async => good(
            checkout(
              ++calls < 3 ? CheckoutStatus.pending : CheckoutStatus.completed,
              redirect: null,
            ),
          ),
        );
        cubit.onPayPageClosed();
        expect(cubit.state.step, TopUpStep.confirming);
        await Future<void>.delayed(const Duration(milliseconds: 120));
        expect(cubit.state.step, TopUpStep.done);
        verify(() => wallet.refreshMyWallet()).called(1);
      },
    );

    test('closing the page also confirms with the server', () async {
      await openPage();
      when(() => repo.status('p1')).thenAnswer(
        (_) async => good(checkout(CheckoutStatus.failed, redirect: null)),
      );
      cubit.onPayPageClosed();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(cubit.state.step, TopUpStep.failed);
    });

    test('the return URL alone never completes a top-up', () async {
      await openPage();
      when(() => repo.status('p1')).thenAnswer(
        (_) async => good(checkout(CheckoutStatus.pending, redirect: null)),
      );
      cubit.onPayPageClosed();
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(cubit.state.step, TopUpStep.confirming);
      verifyNever(() => wallet.refreshMyWallet());
    });

    test(
      'still pending after the wait, and Check again polls once more',
      () async {
        await openPage();
        when(() => repo.status('p1')).thenAnswer(
          (_) async => good(checkout(CheckoutStatus.pending, redirect: null)),
        );
        cubit.onPayPageClosed();
        await Future<void>.delayed(const Duration(milliseconds: 400));
        expect(cubit.state.step, TopUpStep.stillPending);

        when(() => repo.status('p1')).thenAnswer(
          (_) async => good(checkout(CheckoutStatus.completed, redirect: null)),
        );
        cubit.checkAgain();
        await Future<void>.delayed(const Duration(milliseconds: 60));
        expect(cubit.state.step, TopUpStep.done);
      },
    );

    test('a failed status check keeps waiting', () async {
      await openPage();
      var calls = 0;
      when(() => repo.status('p1')).thenAnswer(
        (_) async => ++calls < 3
            ? bad(const FuelFailure(FuelErrorCode.offline))
            : good(checkout(CheckoutStatus.completed, redirect: null)),
      );
      cubit.onPayPageClosed();
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(cubit.state.step, TopUpStep.done);
    });

    test('retry after a failure starts again with a new key', () async {
      await openPage();
      when(() => repo.status('p1')).thenAnswer(
        (_) async => good(checkout(CheckoutStatus.failed, redirect: null)),
      );
      cubit.onPayPageClosed();
      await Future<void>.delayed(const Duration(milliseconds: 40));
      cubit.retry();
      expect(cubit.state.step, TopUpStep.amount);
      await cubit.pay();
      verify(() => repo.newKey()).called(2);
    });

    test('close stops the poller', () async {
      await openPage();
      var calls = 0;
      when(() => repo.status('p1')).thenAnswer((_) async {
        calls++;
        return good(checkout(CheckoutStatus.pending, redirect: null));
      });
      cubit.onPayPageClosed();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await cubit.close();
      final seen = calls;
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(calls, seen);
    });
  });
}
