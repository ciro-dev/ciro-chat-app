import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/payment/domain/entities/minutes_package.dart';
import 'package:ciro_chat_app/features/payment/domain/entities/payment.dart';
import 'package:ciro_chat_app/features/payment/domain/repositories/minutes_repository.dart';
import 'package:ciro_chat_app/features/payment/presentation/bloc/buy_minutes_cubit.dart';
import 'package:ciro_chat_app/features/payment/presentation/bloc/minutes_shop.dart';
import 'package:ciro_chat_app/features/translation/domain/repositories/translation_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

import '../minutes_shop_stub.dart';

class _MockTranslation extends Mock implements TranslationRepository {}

void main() {
  setUpAll(() => registerFallbackValue(kMinutesPackages.first));

  late MockMinutesRepository repo;
  late _MockTranslation translation;
  late MinutesShop shop;
  late BuyMinutesCubit cubit;
  late int balance;
  late List<String> keys;

  final payPage = Uri.parse('https://pay.edfapay.com/x');

  MinutesPurchaseStarted started(
    PaymentNext next, {
    CheckoutStatus status = CheckoutStatus.pending,
  }) => MinutesPurchaseStarted(
    StartedPayment(paymentId: 'pay1', status: status, next: next),
  );

  void answerBuy(MinutesPurchase Function() answer) =>
      when(
        () => repo.buy(any(), idempotencyKey: any(named: 'idempotencyKey')),
      ).thenAnswer((i) async {
        keys.add(i.namedArguments[#idempotencyKey] as String);
        return right(answer());
      });

  setUp(() {
    repo = MockMinutesRepository();
    translation = _MockTranslation();
    balance = 0;
    keys = [];
    var n = 0;
    when(repo.newKey).thenAnswer((_) => 'key-${++n}');
    when(repo.packages).thenAnswer((_) async => const Right(kMinutesPackages));
    when(translation.remainingSeconds).thenAnswer((_) async => Right(balance));
    shop = MinutesShop(repo);
    cubit = BuyMinutesCubit(repo, shop, translation);
    cubit.flow
      ..pollDelays = const [Duration(milliseconds: 5)]
      ..confirmFor = const Duration(milliseconds: 60);
  });
  tearDown(() async {
    await cubit.close();
    await shop.close();
  });

  Future<void> wait([int ms = 30]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  test('shows the balance and the packages of the server', () async {
    balance = 720;
    await cubit.load();
    await wait(1);
    expect(cubit.state.step, BuyMinutesStep.choosing);
    expect(cubit.state.packages, kMinutesPackages);
    expect(cubit.state.selected, kMinutesPackages[1]);
    expect(cubit.state.remainingSeconds, 720);
    expect(shop.state, kMinutesPackages);
  });

  test('a paid purchase ends with the new balance', () async {
    await cubit.load();
    answerBuy(() => started(PaymentRedirect(payPage)));
    when(
      () => repo.status('pay1'),
    ).thenAnswer((_) async => const Right(CheckoutStatus.completed));

    await cubit.buy();
    expect(cubit.state.step, BuyMinutesStep.paying);
    expect(cubit.state.payPage, payPage);

    balance = 180 * 60;
    cubit.onPayPageClosed();
    await wait();
    expect(cubit.state.step, BuyMinutesStep.done);
    expect(cubit.state.remainingSeconds, 180 * 60);
    expect(cubit.state.payPage, isNull);
  });

  test('a mock payment has no page to open', () async {
    await cubit.load();
    answerBuy(
      () => started(const PaymentNone(), status: CheckoutStatus.completed),
    );
    await cubit.buy();
    expect(cubit.state.step, BuyMinutesStep.done);
  });

  test('a double tap buys once', () async {
    await cubit.load();
    answerBuy(() => started(PaymentRedirect(payPage)));
    await Future.wait([cubit.buy(), cubit.buy()]);
    expect(keys, ['key-1']);
  });

  test('trying again after a lost connection reuses the key', () async {
    await cubit.load();
    when(
      () => repo.buy(any(), idempotencyKey: any(named: 'idempotencyKey')),
    ).thenAnswer((i) async {
      keys.add(i.namedArguments[#idempotencyKey] as String);
      return const Left(FuelFailure(FuelErrorCode.offline));
    });
    await cubit.buy();
    expect(cubit.state.step, BuyMinutesStep.choosing);
    expect(cubit.state.error, FuelErrorCode.offline);
    await cubit.buy();
    expect(keys, ['key-1', 'key-1']);

    // Another package is another purchase.
    cubit.select(kMinutesPackages.first);
    expect(cubit.state.error, isNull);
    await cubit.buy();
    expect(keys.last, 'key-2');
  });

  group('price_changed', () {
    const renewed = MinutesPackage(
      packageId: 'p180',
      minutes: 180,
      priceHalalas: 5500,
    );

    setUp(() async {
      await cubit.load();
      answerBuy(() => const MinutesPriceChanged());
    });

    test('shows the new price and buys only when the user agrees', () async {
      when(
        repo.packages,
      ).thenAnswer((_) async => right([kMinutesPackages.first, renewed]));
      await cubit.buy();
      expect(cubit.state.step, BuyMinutesStep.priceChanged);
      expect(cubit.state.selected, renewed);
      expect(keys, hasLength(1));

      answerBuy(() => started(PaymentRedirect(payPage)));
      await cubit.buy();
      verify(() => repo.buy(renewed, idempotencyKey: 'key-2')).called(1);
      expect(cubit.state.step, BuyMinutesStep.paying);
    });

    test('refusing the new price goes back to the packages', () async {
      when(repo.packages).thenAnswer((_) async => right([renewed]));
      await cubit.buy();
      cubit.refuseNewPrice();
      expect(cubit.state.step, BuyMinutesStep.choosing);
      expect(cubit.state.selected, renewed);
      expect(keys, hasLength(1));
    });

    test('a package that is gone cannot be bought', () async {
      when(
        repo.packages,
      ).thenAnswer((_) async => right([kMinutesPackages.first]));
      await cubit.buy();
      expect(cubit.state.step, BuyMinutesStep.choosing);
      expect(cubit.state.error, FuelErrorCode.notFound);
      expect(cubit.state.selected, kMinutesPackages.first);
    });
  });

  test('an unknown start is settled by asking the server', () async {
    await cubit.load();
    when(
      () => repo.buy(any(), idempotencyKey: any(named: 'idempotencyKey')),
    ).thenAnswer(
      (_) async => const Left(
        FuelFailure(FuelErrorCode.checkoutUncertain, paymentId: 'pay9'),
      ),
    );
    when(
      () => repo.status('pay9'),
    ).thenAnswer((_) async => const Right(CheckoutStatus.failed));
    await cubit.buy();
    await wait();
    expect(cubit.state.step, BuyMinutesStep.failed);
    cubit.chooseAgain();
    expect(cubit.state.step, BuyMinutesStep.choosing);
  });

  test('a page outside edfapay.com is never opened', () async {
    await cubit.load();
    answerBuy(
      () => started(PaymentRedirect(Uri.parse('https://edfapay.com.evil.io'))),
    );
    await cubit.buy();
    expect(cubit.state.payPage, isNull);
    expect(cubit.state.error, FuelErrorCode.checkoutUnavailable);
  });

  test('a slow payment ends as still pending, and can be checked', () async {
    await cubit.load();
    answerBuy(() => started(const PaymentNone()));
    when(
      () => repo.status('pay1'),
    ).thenAnswer((_) async => const Right(CheckoutStatus.pending));
    await cubit.buy();
    expect(cubit.state.step, BuyMinutesStep.confirming);
    await wait(90);
    expect(cubit.state.step, BuyMinutesStep.stillPending);

    when(
      () => repo.status('pay1'),
    ).thenAnswer((_) async => const Right(CheckoutStatus.completed));
    cubit.checkAgain();
    await wait();
    expect(cubit.state.step, BuyMinutesStep.done);
  });

  test('packages that cannot be read can be loaded again', () async {
    when(
      repo.packages,
    ).thenAnswer((_) async => const Left(FuelFailure(FuelErrorCode.offline)));
    await cubit.load();
    expect(cubit.state.step, BuyMinutesStep.loadFailed);
    expect(cubit.state.error, FuelErrorCode.offline);
  });
}
