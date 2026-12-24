import 'package:injectable/injectable.dart';

import '../../../../core/services/idempotency_key_service.dart';
import '../../../ciro_fuel/data/datasources/fuel_api.dart';
import '../../../ciro_fuel/data/datasources/fuel_error_mapper.dart';

/// `POST /ciro-fuel-payment/checkout` and `GET /ciro-fuel-payment/:id`
/// (contracts §8).
@lazySingleton
class TopUpRemoteDataSource {
  TopUpRemoteDataSource(this._api, this._keys);

  final FuelApi _api;
  final IdempotencyKeyService _keys;

  /// A fresh `Idempotency-Key` for one Pay intent.
  String newKey() => _keys.next();

  Future<Map<String, dynamic>?> checkout({
    required int amountHalalas,
    required String idempotencyKey,
    String? email,
  }) async {
    final data = await _api.post(
      '/ciro-fuel-payment/checkout',
      body: {
        'amountHalalas': amountHalalas,
        if (email != null && email.isNotEmpty) 'email': email,
      },
      headers: {'Idempotency-Key': idempotencyKey},
      op: FuelOperation.checkout,
    );
    return data is Map<String, dynamic> ? data : null;
  }

  Future<Map<String, dynamic>?> status(String paymentId) async {
    final data = await _api.get(
      '/ciro-fuel-payment/$paymentId',
      op: FuelOperation.checkout,
    );
    return data is Map<String, dynamic> ? data : null;
  }
}
