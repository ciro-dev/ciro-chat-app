import 'package:equatable/equatable.dart';

import 'payment.dart';

/// `POST /ciro-fuel-payment/checkout` and `GET /ciro-fuel-payment/:id`.
class TopUpCheckout extends Equatable {
  const TopUpCheckout({
    required this.paymentId,
    required this.orderId,
    required this.amountHalalas,
    required this.status,
    this.redirectUrl,
  });

  final String paymentId;
  final String orderId;
  final int amountHalalas;
  final CheckoutStatus status;

  /// Only set while the checkout is open.
  final Uri? redirectUrl;

  /// A top-up is always paid on EdfaPay's page, so an open one without a page
  /// is a page that can't be trusted, never "nothing to pay".
  StartedPayment get started => StartedPayment(
    paymentId: paymentId,
    status: status,
    next: PaymentRedirect(redirectUrl),
  );

  @override
  List<Object?> get props => [
    paymentId,
    orderId,
    amountHalalas,
    status,
    redirectUrl,
  ];
}
