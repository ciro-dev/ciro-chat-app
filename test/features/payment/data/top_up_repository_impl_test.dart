import 'package:ciro_chat_app/core/services/idempotency_key_service.dart';
import 'package:ciro_chat_app/features/payment/data/datasources/top_up_remote_data_source.dart';
import 'package:ciro_chat_app/features/payment/data/repositories/top_up_repository_impl.dart';
import 'package:ciro_chat_app/features/payment/domain/entities/payment.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/payment/domain/entities/top_up.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../ciro_fuel/data/repositories/repo_test_harness.dart';

Map<String, dynamic> ok(String status, {String? redirect}) => {
  'paymentId': 'p1',
  'orderId': 'o1',
  'amountHalalas': 5000,
  'currency': 'SAR',
  'status': status,
  'redirectUrl': redirect,
};

void main() {
  late RepoHarness h;
  late TopUpRepositoryImpl repo;

  setUp(() async {
    h = await RepoHarness.create();
    repo = TopUpRepositoryImpl(
      TopUpRemoteDataSource(h.api, const IdempotencyKeyService()),
    )..inProgressWait = Duration.zero;
  });
  tearDown(() => h.dispose());

  FuelFailure failureOf(dynamic either) =>
      either.match((f) => f, (_) => throw StateError('expected a failure'))
          as FuelFailure;

  TopUpCheckout checkoutOf(dynamic either) =>
      either.match((f) => throw StateError('failed: ${f.code}'), (c) => c)
          as TopUpCheckout;

  test('the Idempotency-Key header is sent, and reused on a retry', () async {
    final keys = <String?>[];
    h.adapter.routes['POST /ciro-fuel-payment/checkout'] = (o) {
      keys.add(o.headers['Idempotency-Key'] as String?);
      return keys.length == 1
          ? Reply.error(
              400,
              'An email address is required to start an EdfaPay checkout',
            )
          : Reply.ok(ok('pending', redirect: 'https://pay.edfapay.com/x'));
    };
    final key = repo.newKey();
    expect(key, isNotEmpty);
    expect(
      failureOf(
        await repo.checkout(amountHalalas: 5000, idempotencyKey: key),
      ).code,
      FuelErrorCode.checkoutEmailRequired,
    );
    final c = checkoutOf(
      await repo.checkout(
        amountHalalas: 5000,
        idempotencyKey: key,
        email: 'a@b.co',
      ),
    );
    expect(c.redirectUrl, Uri.parse('https://pay.edfapay.com/x'));
    expect(keys, [key, key]);
  });

  test('the email goes in the body only when given', () async {
    final bodies = <Object?>[];
    h.adapter.routes['POST /ciro-fuel-payment/checkout'] = (o) {
      bodies.add(o.data);
      return Reply.ok(ok('pending'));
    };
    await repo.checkout(amountHalalas: 5000, idempotencyKey: 'k');
    await repo.checkout(
      amountHalalas: 5000,
      idempotencyKey: 'k',
      email: 'a@b.co',
    );
    expect(bodies, [
      {'amountHalalas': 5000},
      {'amountHalalas': 5000, 'email': 'a@b.co'},
    ]);
  });

  test('400 name or phone → checkoutProfileIncomplete', () async {
    h.adapter.on(
      'POST /ciro-fuel-payment/checkout',
      Reply.error(
        400,
        'A name and phone number are required to start an EdfaPay checkout',
      ),
    );
    expect(
      failureOf(
        await repo.checkout(amountHalalas: 5000, idempotencyKey: 'k'),
      ).code,
      FuelErrorCode.checkoutProfileIncomplete,
    );
  });

  test('409 different amount → one retry with a new key', () async {
    final keys = <String?>[];
    h.adapter.routes['POST /ciro-fuel-payment/checkout'] = (o) {
      keys.add(o.headers['Idempotency-Key'] as String?);
      return keys.length == 1
          ? Reply.error(
              409,
              'Idempotency key was already used with a different amount',
            )
          : Reply.ok(ok('pending', redirect: 'https://pay.edfapay.com/x'));
    };
    final c = checkoutOf(
      await repo.checkout(amountHalalas: 5000, idempotencyKey: 'old'),
    );
    expect(c.status, CheckoutStatus.pending);
    expect(keys.first, 'old');
    expect(keys.last, isNot('old'));
  });

  test('409 in progress → wait, then retry with the same key', () async {
    final keys = <String?>[];
    h.adapter.routes['POST /ciro-fuel-payment/checkout'] = (o) {
      keys.add(o.headers['Idempotency-Key'] as String?);
      return keys.length < 3
          ? Reply.error(
              409,
              'Checkout initialization is already in progress for this idempotency key',
            )
          : Reply.ok(ok('pending', redirect: 'https://pay.edfapay.com/x'));
    };
    checkoutOf(
      await repo.checkout(amountHalalas: 5000, idempotencyKey: 'same'),
    );
    expect(keys, ['same', 'same', 'same']);
  });

  test('409 in progress forever gives up after the retries', () async {
    h.adapter.on(
      'POST /ciro-fuel-payment/checkout',
      Reply.error(
        409,
        'Checkout initialization is already in progress for this idempotency key',
      ),
    );
    repo.inProgressRetries = 2;
    final f = failureOf(
      await repo.checkout(amountHalalas: 5000, idempotencyKey: 'k'),
    );
    expect(f.statusCode, 409);
    expect(h.adapter.calls, hasLength(3));
  });

  test('502 with a paymentId → checkoutUncertain carrying the id', () async {
    h.adapter.routes['POST /ciro-fuel-payment/checkout'] = (_) => _Uncertain();
    final f = failureOf(
      await repo.checkout(amountHalalas: 5000, idempotencyKey: 'k'),
    );
    expect(f.code, FuelErrorCode.checkoutUncertain);
    expect(f.paymentId, 'p9');
  });

  test('502 without a paymentId, or 503 → checkoutUnavailable', () async {
    h.adapter.on(
      'POST /ciro-fuel-payment/checkout',
      Reply.error(502, 'EdfaPay rejected checkout initialization'),
    );
    expect(
      failureOf(
        await repo.checkout(amountHalalas: 5000, idempotencyKey: 'k'),
      ).code,
      FuelErrorCode.checkoutUnavailable,
    );
    h.adapter.on(
      'POST /ciro-fuel-payment/checkout',
      Reply.error(503, 'EdfaPay checkout is not configured'),
    );
    expect(
      failureOf(
        await repo.checkout(amountHalalas: 5000, idempotencyKey: 'k'),
      ).code,
      FuelErrorCode.checkoutUnavailable,
    );
  });

  test(
    'status: 404 → notFound, offline → offline, found → the checkout',
    () async {
      h.adapter.on(
        'GET /ciro-fuel-payment/p1',
        Reply.error(404, 'Payment order not found'),
      );
      expect(failureOf(await repo.status('p1')).code, FuelErrorCode.notFound);
      h.adapter.on('GET /ciro-fuel-payment/p1', Reply.offline());
      expect(failureOf(await repo.status('p1')).code, FuelErrorCode.offline);
      h.adapter.on('GET /ciro-fuel-payment/p1', Reply.ok(ok('completed')));
      expect(
        checkoutOf(await repo.status('p1')).status,
        CheckoutStatus.completed,
      );
    },
  );

  test('checkout offline → offline', () async {
    h.adapter.on('POST /ciro-fuel-payment/checkout', Reply.offline());
    expect(
      failureOf(
        await repo.checkout(amountHalalas: 5000, idempotencyKey: 'k'),
      ).code,
      FuelErrorCode.offline,
    );
  });
}

/// 502 whose body is `{ message: { message, paymentId } }` (rest-api §8.2).
class _Uncertain extends Reply {
  _Uncertain() : super.error(502, 'x');

  @override
  Object? get body => {
    'success': false,
    'statusCode': 502,
    'message': {
      'message':
          'EdfaPay checkout outcome is unknown; check the payment status',
      'paymentId': 'p9',
    },
  };
}
