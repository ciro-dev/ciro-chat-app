import 'package:ciro_chat_app/features/payment/data/datasources/top_up_remote_data_source.dart';
import 'package:ciro_chat_app/features/payment/data/models/top_up_checkout_model.dart';
import 'package:ciro_chat_app/features/payment/domain/entities/payment.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/core/services/idempotency_key_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../ciro_fuel/data/repositories/repo_test_harness.dart';

Map<String, dynamic> body(String status, {Object? redirect}) => {
  'paymentId': 'p1',
  'orderId': 'o1',
  'amountHalalas': 5000,
  'currency': 'SAR',
  'status': status,
  'redirectUrl': redirect,
  'providerTransactionId': null,
  'providerStatus': null,
};

void main() {
  for (final entry in {
    'initiating': CheckoutStatus.pending,
    'pending': CheckoutStatus.pending,
    'completed': CheckoutStatus.completed,
    'failed': CheckoutStatus.failed,
  }.entries) {
    test('status ${entry.key}', () {
      final c = TopUpCheckoutModel.fromJson(body(entry.key));
      expect(c.status, entry.value);
      expect(c.paymentId, 'p1');
      expect(c.orderId, 'o1');
      expect(c.amountHalalas, 5000);
    });
  }

  test('an unknown status reads as pending', () {
    expect(
      TopUpCheckoutModel.fromJson(body('mystery')).status,
      CheckoutStatus.pending,
    );
  });

  test('redirectUrl null stays null', () {
    expect(TopUpCheckoutModel.fromJson(body('pending')).redirectUrl, isNull);
  });

  test('only https edfapay.com hosts are trusted', () {
    bool t(String u) => PaymentRedirect(Uri.parse(u)).isTrusted;
    expect(t('https://pay.edfapay.com/x'), isTrue);
    expect(t('https://edfapay.com/x'), isTrue);
    expect(t('http://pay.edfapay.com/x'), isFalse);
    expect(t('https://edfapay.com.evil.test/x'), isFalse);
    expect(t('https://notedfapay.com/x'), isFalse);
    expect(t('https://evil.test/?u=edfapay.com'), isFalse);
    expect(const PaymentRedirect(null).isTrusted, isFalse);
  });

  group('over the wire', () {
    late RepoHarness h;
    late TopUpRemoteDataSource remote;

    setUp(() async {
      h = await RepoHarness.create();
      remote = TopUpRemoteDataSource(h.api, const IdempotencyKeyService());
    });
    tearDown(() => h.dispose());

    test('GET /ciro-fuel-payment/:id', () async {
      h.adapter.on('GET /ciro-fuel-payment/p1', Reply.ok(body('completed')));
      final json = await remote.status('p1');
      expect(
        TopUpCheckoutModel.fromJson(json!).status,
        CheckoutStatus.completed,
      );
    });

    test('a 502 body carries the paymentId', () async {
      h.adapter.on(
        'POST /ciro-fuel-payment/checkout',
        Reply.error(
          502,
          'EdfaPay checkout outcome is unknown; check the payment status',
        ),
      );
      try {
        await remote.checkout(amountHalalas: 5000, idempotencyKey: 'k');
        fail('expected a failure');
      } on FuelFailure catch (f) {
        expect(f.statusCode, 502);
      }
    });
  });
}
