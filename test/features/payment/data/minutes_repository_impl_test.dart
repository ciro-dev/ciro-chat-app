import 'package:ciro_chat_app/core/services/idempotency_key_service.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/payment/data/datasources/minutes_remote_data_source.dart';
import 'package:ciro_chat_app/features/payment/data/repositories/minutes_repository_impl.dart';
import 'package:ciro_chat_app/features/payment/domain/entities/minutes_package.dart';
import 'package:ciro_chat_app/features/payment/domain/entities/payment.dart';
import 'package:ciro_chat_app/features/payment/domain/repositories/minutes_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

import '../../ciro_fuel/data/repositories/repo_test_harness.dart';
import '../apple_stub.dart';

const _package = MinutesPackage(
  packageId: 'p180',
  minutes: 180,
  priceHalalas: 4950,
);

void main() {
  late RepoHarness h;
  late MinutesRepositoryImpl repo;
  late FakeAppStore apple;

  /// The same server, from an iPhone.
  MinutesRepositoryImpl onIPhone() => MinutesRepositoryImpl(
    MinutesRemoteDataSource(h.client, h.api, const IdempotencyKeyService()),
    apple = FakeAppStore(),
  );

  setUp(() async {
    h = await RepoHarness.create();
    repo = MinutesRepositoryImpl(
      MinutesRemoteDataSource(h.client, h.api, const IdempotencyKeyService()),
      apple = FakeAppStore(isHere: false),
    )..inProgressWait = Duration.zero;
  });
  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    await h.dispose();
  });

  T right<T>(Either<FuelFailure, T> e) =>
      e.match((f) => throw StateError('failed: ${f.code}'), (v) => v);
  FuelFailure left<T>(Either<FuelFailure, T> e) =>
      e.match((f) => f, (_) => throw StateError('expected a failure'));

  test('packages: the server decides minutes, prices and order', () async {
    h.adapter.routes['GET /translation/packages'] = (o) => Reply.ok([
      {
        'packageId': 'p180',
        'name': '180',
        'minutes': 180,
        'priceHalalas': 4950,
        'appleProductId': 'apple.180',
      },
      {'packageId': 'p60', 'name': '60', 'minutes': 60, 'priceHalalas': 1900},
    ]);
    expect(right(await repo.packages()), const [
      MinutesPackage(
        packageId: 'p180',
        minutes: 180,
        priceHalalas: 4950,
        appleProductId: 'apple.180',
      ),
      MinutesPackage(packageId: 'p60', minutes: 60, priceHalalas: 1900),
    ]);
  });

  test('packages: an iPhone asks for the iOS list, Android does not', () async {
    final platforms = <Object?>[];
    h.adapter.routes['GET /translation/packages'] = (o) {
      platforms.add(o.queryParameters['platform']);
      return Reply.ok(<Object?>[]);
    };
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(right(await repo.packages()), isEmpty);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await repo.packages();
    expect(platforms, [null, 'ios']);
  });

  test('buy sends the package, the shown price and the key', () async {
    h.adapter.routes['POST /translation/purchases'] = (o) {
      expect(o.data, {'packageId': 'p180', 'shownPriceHalalas': 4950});
      expect(o.headers['Idempotency-Key'], 'key-1');
      return Reply.ok({
        'paymentId': 'pay1',
        'status': 'pending',
        'next': {'kind': 'redirect', 'url': 'https://pay.edfapay.com/x'},
        'remainingSeconds': 0,
      });
    };
    final answer = right(await repo.buy(_package, idempotencyKey: 'key-1'));
    expect(
      (answer as MinutesPurchaseStarted).payment,
      StartedPayment(
        paymentId: 'pay1',
        status: CheckoutStatus.pending,
        next: PaymentRedirect(Uri.parse('https://pay.edfapay.com/x')),
      ),
    );
  });

  test('buy: an iPhone names itself, Android does not', () async {
    final platforms = <Object?>[];
    h.adapter.routes['POST /translation/purchases'] = (o) {
      platforms.add((o.data as Map)['platform']);
      return Reply.ok({
        'paymentId': 'pay1',
        'status': 'pending',
        'next': {'kind': 'none'},
      });
    };
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    right(await repo.buy(_package, idempotencyKey: 'k1'));
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    right(await repo.buy(_package, idempotencyKey: 'k2'));
    expect(platforms, [null, 'ios']);
  });

  test('buy: price_changed is an answer, not a failure', () async {
    h.adapter.routes['POST /translation/purchases'] = (_) =>
        Reply.error(409, 'price_changed');
    expect(
      right(await repo.buy(_package, idempotencyKey: 'k')),
      isA<MinutesPriceChanged>(),
    );
  });

  test('buy: a purchase still being made is asked for again', () async {
    var calls = 0;
    h.adapter.routes['POST /translation/purchases'] = (o) {
      expect(o.headers['Idempotency-Key'], 'k');
      return ++calls == 1
          ? Reply.error(
              409,
              'Checkout initialization is already in progress for this '
              'idempotency key',
            )
          : Reply.ok({
              'paymentId': 'pay1',
              'status': 'completed',
              'next': {'kind': 'none'},
            });
    };
    final answer = right(await repo.buy(_package, idempotencyKey: 'k'));
    expect(calls, 2);
    expect(
      (answer as MinutesPurchaseStarted).payment.status,
      CheckoutStatus.completed,
    );
  });

  test('buy: an answer without a payment is a failure', () async {
    h.adapter.routes['POST /translation/purchases'] = (_) =>
        Reply.ok({'status': 'pending'});
    expect(
      left(await repo.buy(_package, idempotencyKey: 'k')).code,
      FuelErrorCode.unknown,
    );
  });

  test('status reads GET /payments/:id', () async {
    h.adapter.routes['GET /payments/pay1'] = (_) => Reply.ok({
      'paymentId': 'pay1',
      'purpose': 'translation_minutes',
      'status': 'completed',
    });
    expect(right(await repo.status('pay1')), CheckoutStatus.completed);
  });

  group('on iPhone', () {
    setUp(() {
      h.adapter.routes['GET /translation/packages'] = (o) => Reply.ok([
        {
          'packageId': 'p60',
          'minutes': 60,
          'priceHalalas': 1900,
          'appleProductId': 'apple.60',
        },
        {
          'packageId': 'p180',
          'minutes': 180,
          'priceHalalas': 4950,
          'appleProductId': 'apple.180',
        },
        {'packageId': 'p600', 'minutes': 600, 'priceHalalas': 129900},
      ]);
    });

    test("only what Apple sells is for sale, at Apple's price", () async {
      final repo = onIPhone();
      apple.sells = {'apple.180': '\$12.99'};
      expect(right(await repo.packages()), const [
        MinutesPackage(
          packageId: 'p180',
          minutes: 180,
          priceHalalas: 4950,
          appleProductId: 'apple.180',
          storePrice: '\$12.99',
        ),
      ]);
    });

    test('nothing is shown at another price when Apple is away', () async {
      final repo = onIPhone();
      apple.failure = Exception('away');
      expect(
        left(await repo.packages()).code,
        FuelErrorCode.checkoutUnavailable,
      );
    });

    test('the signed transaction goes to the server', () async {
      final bodies = <Object?>[];
      h.adapter.routes['POST /payments/apple/transactions'] = (o) {
        bodies.add(o.data);
        return Reply.ok({
          'paymentId': 'pay1',
          'status': 'completed',
          'remainingSeconds': 10800,
        });
      };
      final repo = onIPhone();
      expect(
        right(await repo.sendAppleTransaction('jws', paymentId: 'pay1')),
        CheckoutStatus.completed,
      );
      await repo.sendAppleTransaction('jws');
      expect(bodies, [
        {'signedTransaction': 'jws', 'paymentId': 'pay1'},
        {'signedTransaction': 'jws'},
      ]);
    });

    test('a refusal keeps its status code', () async {
      h.adapter.routes['POST /payments/apple/transactions'] = (o) =>
          Reply.error(403, 'Not your purchase');
      final failure = left(await onIPhone().sendAppleTransaction('jws'));
      expect(failure.statusCode, 403);
    });
  });
}
