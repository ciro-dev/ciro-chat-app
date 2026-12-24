import 'package:fpdart/fpdart.dart';

import '../../../ciro_fuel/domain/entities/fuel_failure.dart';
import '../entities/top_up.dart';

/// Wallet top-up by EdfaPay checkout (R22). The result is only ever read from
/// the server; the webview's return URL decides nothing.
abstract interface class TopUpRepository {
  /// One key per Pay intent; reuse it for retries of the same amount.
  String newKey();

  /// Starts a checkout. A 409 "different amount" is retried once with a fresh
  /// key; a 409 "in progress" is retried with the same key after a short wait.
  Future<Either<FuelFailure, TopUpCheckout>> checkout({
    required int amountHalalas,
    required String idempotencyKey,
    String? email,
  });

  Future<Either<FuelFailure, TopUpCheckout>> status(String paymentId);
}
