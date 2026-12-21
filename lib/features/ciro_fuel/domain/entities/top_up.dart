import 'package:equatable/equatable.dart';

import 'fuel_enums.dart';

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
  final TopUpStatus status;

  /// Only set while the checkout is open.
  final Uri? redirectUrl;

  @override
  List<Object?> get props => [
    paymentId,
    orderId,
    amountHalalas,
    status,
    redirectUrl,
  ];
}
