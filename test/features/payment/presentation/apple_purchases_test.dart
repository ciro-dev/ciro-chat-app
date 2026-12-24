import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/payment/domain/entities/payment.dart';
import 'package:ciro_chat_app/features/payment/domain/services/app_store.dart';
import 'package:ciro_chat_app/features/payment/presentation/bloc/apple_purchases.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

import '../apple_stub.dart';
import '../minutes_shop_stub.dart';

const _next = PaymentStore(
  storeProductId: 'apple.180',
  accountToken: '11111111-2222-4333-8444-555555555555',
);

void main() {
  late FakeAppStore store;
  late MockMinutesRepository server;
  late MockAuthCubit auth;
  late StreamController<AuthState> signIns;
  late ApplePurchases apple;
  late List<ApplePurchaseStage> stages;
  late List<(String, String?)> sent;
  late Either<FuelFailure, CheckoutStatus> Function() answer;

  /// Call it again inside `fakeAsync`, so its timers follow that clock.
  void start() {
    store = FakeAppStore();
    apple = ApplePurchases(store, server, auth)..start();
    apple.updates.listen((update) => stages.add(update.stage));
    addTearDown(apple.dispose);
  }

  void signedIn(bool value) => when(
    () => auth.state,
  ).thenReturn(value ? const Authenticated() : const Unauthenticated());

  setUp(() {
    server = MockMinutesRepository();
    auth = MockAuthCubit();
    signIns = StreamController<AuthState>.broadcast(sync: true);
    whenListen(auth, signIns.stream);
    signedIn(true);
    stages = [];
    sent = [];
    answer = () => const Right(CheckoutStatus.completed);
    when(
      () => server.sendAppleTransaction(
        any(),
        paymentId: any(named: 'paymentId'),
      ),
    ).thenAnswer((call) async {
      sent.add((
        call.positionalArguments.single as String,
        call.namedArguments[#paymentId] as String?,
      ));
      return answer();
    });
    start();
  });

  test(
    'Apple gets the account token, the server the signed transaction',
    () async {
      await apple.buy(_next, paymentId: 'pay1');
      expect(store.bought, [
        'apple.180 for 11111111-2222-4333-8444-555555555555',
      ]);
      store.report(StorePurchaseStatus.purchased);
      await pumpEventQueue();
      expect(sent, [('signed-1', 'pay1')]);
      expect(store.finished, ['1']);
      expect(stages, [
        ApplePurchaseStage.sending,
        ApplePurchaseStage.completed,
      ]);
    },
  );

  test('is finished only after the server has confirmed it', () async {
    final reply = Completer<Either<FuelFailure, CheckoutStatus>>();
    when(
      () => server.sendAppleTransaction(
        any(),
        paymentId: any(named: 'paymentId'),
      ),
    ).thenAnswer((_) => reply.future);
    store.report(StorePurchaseStatus.purchased);
    await pumpEventQueue();
    expect(store.finished, isEmpty);
    reply.complete(const Right(CheckoutStatus.completed));
    await pumpEventQueue();
    expect(store.finished, ['1']);
  });

  test('a purchase from before the last launch is sent too', () async {
    // Nothing was bought since the start, so the payment is not known.
    store.report(StorePurchaseStatus.purchased, id: '7');
    await pumpEventQueue();
    expect(sent, [('signed-7', null)]);
    expect(store.finished, ['7']);
  });

  test('waits for the user to sign in', () async {
    signedIn(false);
    store.report(StorePurchaseStatus.purchased);
    await pumpEventQueue();
    expect(sent, isEmpty);
    signedIn(true);
    signIns.add(const Authenticated());
    await pumpEventQueue();
    expect(store.finished, ['1']);
  });

  test('keeps it open and tries again while the server is away', () {
    fakeAsync((time) {
      start();
      answer = () => const Left(FuelFailure(FuelErrorCode.offline));
      store.report(StorePurchaseStatus.purchased);
      time.elapse(const Duration(minutes: 30));
      expect(sent.length, greaterThan(5));
      expect(store.finished, isEmpty);
      expect(stages.toSet(), {
        ApplePurchaseStage.sending,
        ApplePurchaseStage.onTheWay,
      });

      answer = () => const Right(CheckoutStatus.completed);
      time.elapse(const Duration(minutes: 5));
      expect(store.finished, ['1']);
      expect(stages.last, ApplePurchaseStage.completed);
      final tries = sent.length;
      time.elapse(const Duration(hours: 1));
      expect(sent, hasLength(tries));
    });
  });

  test('a refused purchase stays open for the next sign-in', () {
    fakeAsync((time) {
      start();
      answer = () =>
          const Left(FuelFailure(FuelErrorCode.forbidden, statusCode: 403));
      store.report(StorePurchaseStatus.purchased);
      time.elapse(const Duration(hours: 1));
      expect(sent, hasLength(1));
      expect(store.finished, isEmpty);
      expect(stages.last, ApplePurchaseStage.notConfirmed);

      // It belongs to the account that signs in now.
      answer = () => const Right(CheckoutStatus.completed);
      signIns.add(const Authenticated());
      time.flushMicrotasks();
      expect(store.finished, ['1']);
    });
  });

  test('a payment the server is still checking is asked for again', () {
    fakeAsync((time) {
      start();
      answer = () => const Right(CheckoutStatus.pending);
      store.report(StorePurchaseStatus.purchased);
      time.elapse(const Duration(seconds: 2));
      expect(stages.last, ApplePurchaseStage.notConfirmed);
      expect(store.finished, isEmpty);
      answer = () => const Right(CheckoutStatus.completed);
      time.elapse(const Duration(seconds: 2));
      expect(store.finished, ['1']);
    });
  });

  test('the same transaction twice is sent once', () async {
    store
      ..report(StorePurchaseStatus.purchased)
      ..report(StorePurchaseStatus.purchased);
    await pumpEventQueue();
    store.report(StorePurchaseStatus.purchased);
    await pumpEventQueue();
    expect(sent, hasLength(1));
    expect(
      stages.where((stage) => stage == ApplePurchaseStage.completed),
      hasLength(1),
    );
  });

  test('a cancel and a wait for approval send nothing', () async {
    await apple.buy(_next, paymentId: 'pay1');
    store
      ..report(StorePurchaseStatus.cancelled)
      ..report(StorePurchaseStatus.waitingForApproval);
    await pumpEventQueue();
    expect(stages, [
      ApplePurchaseStage.cancelled,
      ApplePurchaseStage.waitingForApproval,
    ]);
    expect(sent, isEmpty);
    expect(store.finished, isEmpty);

    // The parent says yes later.
    store.report(StorePurchaseStatus.purchased);
    await pumpEventQueue();
    expect(sent, [('signed-1', 'pay1')]);
  });

  test('does not sell a second one while the first is not confirmed', () async {
    answer = () => const Left(FuelFailure(FuelErrorCode.offline));
    store.report(StorePurchaseStatus.purchased);
    await pumpEventQueue();
    await apple.buy(_next, paymentId: 'pay2');
    await pumpEventQueue();
    expect(store.bought, isEmpty);
    expect(sent, hasLength(2));
    expect(stages.last, ApplePurchaseStage.onTheWay);
  });

  test('says what went wrong when the sheet can not open', () async {
    store.failure = Exception('no store');
    await apple.buy(_next, paymentId: 'pay1');
    await pumpEventQueue();
    store.failure = const PurchaseStillOpen();
    await apple.buy(_next, paymentId: 'pay1');
    await pumpEventQueue();
    expect(stages, [
      ApplePurchaseStage.failed,
      // Paid before, so it must not look like nothing happened.
      ApplePurchaseStage.notConfirmed,
    ]);
  });

  test('does not touch the store on other phones', () {
    final android = FakeAppStore(isHere: false);
    ApplePurchases(android, server, auth).start();
    expect(android.isListenedTo, isFalse);
    expect(store.isListenedTo, isTrue);
  });
}
