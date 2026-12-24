import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';

import '../../../ciro_fuel/data/datasources/fuel_error_messages.dart';
import '../../../ciro_fuel/data/models/fuel_json.dart';
import '../../../ciro_fuel/domain/entities/fuel_failure.dart';
import '../../domain/entities/minutes_package.dart';
import '../../domain/entities/payment.dart';
import '../../domain/repositories/minutes_repository.dart';
import '../datasources/minutes_remote_data_source.dart';

@LazySingleton(as: MinutesRepository)
class MinutesRepositoryImpl implements MinutesRepository {
  MinutesRepositoryImpl(this._remote);

  final MinutesRemoteDataSource _remote;

  /// How long to wait before retrying "already in progress".
  @visibleForTesting
  Duration inProgressWait = const Duration(seconds: 2);

  static const _inProgressRetries = 3;

  @override
  String newKey() => _remote.newKey();

  @override
  Future<Either<FuelFailure, List<MinutesPackage>>> packages() async {
    try {
      return right([
        for (final json in await _remote.packages())
          MinutesPackage(
            packageId: readString(json['packageId']),
            minutes: readInt(json['minutes']),
            priceHalalas: readInt(json['priceHalalas']),
            appleProductId: readStringOrNull(json['appleProductId']),
          ),
      ]);
    } on FuelFailure catch (f) {
      return left(f);
    }
  }

  @override
  Future<Either<FuelFailure, MinutesPurchase>> buy(
    MinutesPackage package, {
    required String idempotencyKey,
  }) async {
    for (var tries = 0; ; tries++) {
      try {
        final json = await _remote.buy(
          packageId: package.packageId,
          shownPriceHalalas: package.priceHalalas,
          idempotencyKey: idempotencyKey,
        );
        if (json == null) return right(const MinutesPriceChanged());
        final paymentId = readStringOrNull(json['paymentId']);
        if (paymentId == null) {
          return left(const FuelFailure(FuelErrorCode.unknown));
        }
        return right(
          MinutesPurchaseStarted(
            StartedPayment(
              paymentId: paymentId,
              status: CheckoutStatus.fromWire(json['status']),
              next: PaymentNext.fromJson(json['next']),
            ),
          ),
        );
      } on FuelFailure catch (f) {
        // The first try reached the server and it is still working on it.
        if (f.statusCode == 409 &&
            f.message.contains(FuelErrorMessages.checkoutInProgress) &&
            tries < _inProgressRetries) {
          await Future<void>.delayed(inProgressWait);
          continue;
        }
        return left(f);
      }
    }
  }

  @override
  Future<Either<FuelFailure, CheckoutStatus>> status(String paymentId) async {
    try {
      final json = await _remote.payment(paymentId);
      if (json == null) return left(const FuelFailure(FuelErrorCode.notFound));
      return right(CheckoutStatus.fromWire(json['status']));
    } on FuelFailure catch (f) {
      return left(f);
    }
  }
}
