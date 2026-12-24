import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';

import '../../../ciro_fuel/data/datasources/fuel_error_messages.dart';
import '../../../ciro_fuel/domain/entities/fuel_failure.dart';
import '../../domain/entities/top_up.dart';
import '../../domain/repositories/top_up_repository.dart';
import '../datasources/top_up_remote_data_source.dart';
import '../models/top_up_checkout_model.dart';

@LazySingleton(as: TopUpRepository)
class TopUpRepositoryImpl implements TopUpRepository {
  TopUpRepositoryImpl(this._remote);

  final TopUpRemoteDataSource _remote;

  /// How long to wait before retrying "already in progress".
  @visibleForTesting
  Duration inProgressWait = const Duration(seconds: 2);

  @visibleForTesting
  int inProgressRetries = 3;

  @override
  String newKey() => _remote.newKey();

  @override
  Future<Either<FuelFailure, TopUpCheckout>> checkout({
    required int amountHalalas,
    required String idempotencyKey,
    String? email,
  }) async {
    var key = idempotencyKey;
    var retriedKey = false;
    var waits = 0;
    while (true) {
      try {
        final json = await _remote.checkout(
          amountHalalas: amountHalalas,
          idempotencyKey: key,
          email: email,
        );
        if (json == null) return left(const FuelFailure(FuelErrorCode.unknown));
        return right(TopUpCheckoutModel.fromJson(json));
      } on FuelFailure catch (f) {
        if (f.statusCode == 409) {
          if (f.message.contains(
                FuelErrorMessages.idempotencyDifferentAmount,
              ) &&
              !retriedKey) {
            retriedKey = true;
            key = _remote.newKey();
            continue;
          }
          if (f.message.contains(FuelErrorMessages.checkoutInProgress) &&
              waits < inProgressRetries) {
            waits++;
            await Future<void>.delayed(inProgressWait);
            continue;
          }
        }
        return left(f);
      }
    }
  }

  @override
  Future<Either<FuelFailure, TopUpCheckout>> status(String paymentId) async {
    try {
      final json = await _remote.status(paymentId);
      if (json == null) return left(const FuelFailure(FuelErrorCode.notFound));
      return right(TopUpCheckoutModel.fromJson(json));
    } on FuelFailure catch (f) {
      return left(f);
    }
  }
}
