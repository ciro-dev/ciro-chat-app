import '../../../ciro_fuel/data/models/fuel_json.dart';
import '../../domain/entities/payment.dart';
import '../../domain/entities/top_up.dart';

class TopUpCheckoutModel {
  TopUpCheckoutModel._();

  static TopUpCheckout fromJson(Map<String, dynamic> json) {
    final raw = readStringOrNull(json['redirectUrl']);
    return TopUpCheckout(
      paymentId: readString(json['paymentId']),
      orderId: readString(json['orderId']),
      amountHalalas: readInt(json['amountHalalas']),
      status: CheckoutStatus.fromWire(json['status']),
      redirectUrl: raw == null ? null : Uri.tryParse(raw),
    );
  }
}
