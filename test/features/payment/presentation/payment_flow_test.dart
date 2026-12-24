import 'package:ciro_chat_app/features/payment/domain/entities/payment.dart';
import 'package:ciro_chat_app/features/payment/presentation/bloc/payment_flow.dart';
import 'package:flutter_test/flutter_test.dart';

/// A second product, with nothing of wallet top-up in it: what the shared
/// flow must be enough for.
class _Coffee {
  _Coffee({this.readStatus});

  final Future<CheckoutStatus?> Function(String id)? readStatus;
  final stages = <PaymentStage>[];
  int keys = 0;
  int balance = 0;

  late final flow =
      PaymentFlow(
          newKey: () => 'key-${++keys}',
          readStatus: (id) async => readStatus?.call(id),
          onStage: (stage) {
            stages.add(stage);
            if (stage == PaymentStage.completed) balance++;
          },
        )
        ..pollDelays = const [Duration(milliseconds: 5)]
        ..confirmFor = const Duration(milliseconds: 60);

  Future<void> start(
    PaymentNext next, {
    CheckoutStatus status = CheckoutStatus.pending,
  }) => flow.begin(StartedPayment(paymentId: 'p1', status: status, next: next));
}

void main() {
  Future<void> wait([int ms = 30]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  final page = PaymentRedirect(Uri.parse('https://pay.edfapay.com/x'));

  test('redirect: the pay page opens, then the server decides', () async {
    final coffee = _Coffee(readStatus: (_) async => CheckoutStatus.completed);
    addTearDown(coffee.flow.dispose);
    await coffee.start(page);
    expect(coffee.flow.payPage, page.url);
    expect(coffee.balance, 0);
    coffee.flow.payPageClosed();
    await wait();
    expect(coffee.stages, [
      PaymentStage.paying,
      PaymentStage.confirming,
      PaymentStage.completed,
    ]);
    expect(coffee.flow.payPage, isNull);
    expect(coffee.balance, 1);
  });

  test('none: straight to the result, with no page', () async {
    final done = _Coffee();
    await done.start(const PaymentNone(), status: CheckoutStatus.completed);
    expect(done.stages, [PaymentStage.completed]);

    final open = _Coffee(readStatus: (_) async => CheckoutStatus.completed);
    addTearDown(open.flow.dispose);
    await open.start(const PaymentNone());
    await wait();
    expect(open.stages, [PaymentStage.confirming, PaymentStage.completed]);
    expect(open.balance, 1);
  });

  test('store, and a page that is not EdfaPay, are refused', () async {
    for (final next in [
      const PaymentStore(storeProductId: 's', accountToken: 't'),
      PaymentRedirect(Uri.parse('https://evil.test/x')),
      PaymentRedirect(Uri.parse('http://pay.edfapay.com/x')),
      const PaymentRedirect(null),
    ]) {
      final coffee = _Coffee();
      await coffee.start(next);
      expect(coffee.stages, [PaymentStage.unavailable], reason: '$next');
      expect(coffee.flow.payPage, isNull);
    }
  });

  test('a failed payment adds nothing', () async {
    final coffee = _Coffee(readStatus: (_) async => CheckoutStatus.failed);
    addTearDown(coffee.flow.dispose);
    await coffee.start(page);
    coffee.flow.payPageClosed();
    await wait();
    expect(coffee.stages.last, PaymentStage.failed);
    expect(coffee.balance, 0);
  });

  test('still pending, then Check again finds the money', () async {
    CheckoutStatus? answer; // null: the server can't be reached
    final coffee = _Coffee(readStatus: (_) async => answer);
    addTearDown(coffee.flow.dispose);
    await coffee.start(page);
    coffee.flow.payPageClosed();
    await wait(120);
    expect(coffee.stages.last, PaymentStage.stillPending);
    answer = CheckoutStatus.completed;
    coffee.flow.checkAgain();
    await wait();
    expect(coffee.stages.last, PaymentStage.completed);
    expect(coffee.balance, 1);
  });

  test('a slow answer is counted once', () async {
    final coffee = _Coffee(
      readStatus: (_) async {
        await wait(12);
        return CheckoutStatus.completed;
      },
    );
    addTearDown(coffee.flow.dispose);
    await coffee.start(page);
    coffee.flow.payPageClosed();
    await wait(80);
    expect(coffee.balance, 1);
  });

  test('one key per purchase, reused until it changes or fails', () {
    final flow = _Coffee().flow;
    expect(flow.keyFor('small'), 'key-1');
    expect(flow.keyFor('small'), 'key-1');
    expect(flow.keyFor('large'), 'key-2');
    flow.forgetKey();
    expect(flow.keyFor('large'), 'key-3');
  });

  test('nothing happens after dispose', () async {
    final coffee = _Coffee(readStatus: (_) async => CheckoutStatus.completed);
    await coffee.start(page);
    coffee.flow.payPageClosed();
    coffee.flow.dispose();
    await wait();
    expect(coffee.balance, 0);
  });

  test('next is read from the server answer', () {
    expect(
      PaymentNext.fromJson({'kind': 'redirect', 'url': 'https://edfapay.com/'}),
      PaymentRedirect(Uri.parse('https://edfapay.com/')),
    );
    expect(PaymentNext.fromJson({'kind': 'none'}), const PaymentNone());
    expect(
      PaymentNext.fromJson({
        'kind': 'store',
        'storeProductId': 'm60',
        'accountToken': 'uuid',
      }),
      const PaymentStore(storeProductId: 'm60', accountToken: 'uuid'),
    );
    // A kind this version doesn't know is never "nothing to pay".
    expect(
      (PaymentNext.fromJson({'kind': 'new'}) as PaymentRedirect).isTrusted,
      isFalse,
    );
  });
}
