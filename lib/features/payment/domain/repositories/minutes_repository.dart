import 'package:fpdart/fpdart.dart';

import '../../../ciro_fuel/domain/entities/fuel_failure.dart';
import '../entities/minutes_package.dart';
import '../entities/payment.dart';

/// Answer to [MinutesRepository.buy].
sealed class MinutesPurchase {
  const MinutesPurchase();
}

class MinutesPurchaseStarted extends MinutesPurchase {
  const MinutesPurchaseStarted(this.payment);

  final StartedPayment payment;
}

/// Nothing was charged: the price is no longer the one the user saw.
class MinutesPriceChanged extends MinutesPurchase {
  const MinutesPriceChanged();
}

/// Buying translation minutes.
abstract interface class MinutesRepository {
  /// Empty when minutes are not for sale. On iPhone these are the packages that
  /// Apple sells too, with Apple's price.
  Future<Either<FuelFailure, List<MinutesPackage>>> packages();

  /// One key per purchase; reuse it for retries of the same purchase.
  String newKey();

  Future<Either<FuelFailure, MinutesPurchase>> buy(
    MinutesPackage package, {
    required String idempotencyKey,
  });

  Future<Either<FuelFailure, CheckoutStatus>> status(String paymentId);

  /// Hands Apple's proof of a payment to the server, which adds the minutes.
  /// Sending the same one again is safe.
  Future<Either<FuelFailure, CheckoutStatus>> sendAppleTransaction(
    String signedTransaction, {
    String? paymentId,
  });
}
