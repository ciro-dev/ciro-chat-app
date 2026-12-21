import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/rules/payment_status_order.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only forward', () {
    expect(
      canReplacePaymentStatus(PaymentStatus.pending, PaymentStatus.processing),
      isTrue,
    );
    expect(
      canReplacePaymentStatus(
        PaymentStatus.processing,
        PaymentStatus.completed,
      ),
      isTrue,
    );
    expect(
      canReplacePaymentStatus(PaymentStatus.processing, PaymentStatus.pending),
      isFalse,
    );
    expect(
      canReplacePaymentStatus(
        PaymentStatus.completed,
        PaymentStatus.processing,
      ),
      isFalse,
    );
  });

  test('completed, failed and canceled are terminal', () {
    for (final t in [
      PaymentStatus.completed,
      PaymentStatus.failed,
      PaymentStatus.canceled,
    ]) {
      expect(t.isTerminal, isTrue);
      expect(canReplacePaymentStatus(t, PaymentStatus.pending), isFalse);
      expect(canReplacePaymentStatus(t, PaymentStatus.processing), isFalse);
    }
    expect(PaymentStatus.pending.isTerminal, isFalse);
  });

  test('an equal status is a no-op', () {
    expect(
      canReplacePaymentStatus(
        PaymentStatus.processing,
        PaymentStatus.processing,
      ),
      isTrue,
    );
    expect(
      promotePaymentStatus(PaymentStatus.processing, PaymentStatus.processing),
      PaymentStatus.processing,
    );
  });

  test('promote keeps the higher status', () {
    expect(
      promotePaymentStatus(null, PaymentStatus.pending),
      PaymentStatus.pending,
    );
    expect(
      promotePaymentStatus(PaymentStatus.processing, PaymentStatus.pending),
      PaymentStatus.processing,
    );
    expect(
      promotePaymentStatus(PaymentStatus.pending, PaymentStatus.failed),
      PaymentStatus.failed,
    );
  });
}
