import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../core/services/idempotency_key_service.dart';
import '../../../ciro_fuel/data/datasources/fuel_api.dart';
import '../../../ciro_fuel/data/datasources/fuel_error_mapper.dart';
import '../../../ciro_fuel/data/models/fuel_json.dart';

/// `/translation/packages`, `/translation/purchases`, `/payments/:id` and
/// `/payments/apple/transactions`.
@lazySingleton
class MinutesRemoteDataSource {
  MinutesRemoteDataSource(this._client, this._api, this._keys);

  final DioClient _client;
  final FuelApi _api;
  final IdempotencyKeyService _keys;

  String newKey() => _keys.next();

  /// An iPhone names itself, so the server sells through Apple.
  static Map<String, String> get _platform => {
    if (defaultTargetPlatform == TargetPlatform.iOS) 'platform': 'ios',
  };

  Future<List<Map<String, dynamic>>> packages() async =>
      readMapList(await _api.get('/translation/packages', query: _platform));

  /// Starts a purchase, or returns `null` when the server answers
  /// `price_changed`.
  Future<Map<String, dynamic>?> buy({
    required String packageId,
    required int shownPriceHalalas,
    required String idempotencyKey,
  }) async {
    try {
      final response = await _client.dio.post<dynamic>(
        '/translation/purchases',
        data: {
          'packageId': packageId,
          'shownPriceHalalas': shownPriceHalalas,
          ..._platform,
        },
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      );
      return readMap(
            FuelApi.unwrap(response.data, op: FuelOperation.checkout),
          ) ??
          const {};
    } on DioException catch (e) {
      final response = e.response;
      if (response?.statusCode == 409 &&
          '${response?.data}'.contains('price_changed')) {
        return null;
      }
      throw FuelErrorMapper.fromDio(e, op: FuelOperation.checkout);
    }
  }

  Future<Map<String, dynamic>?> sendAppleTransaction(
    String signedTransaction, {
    String? paymentId,
  }) async {
    try {
      final response = await _client.dio.post<dynamic>(
        '/payments/apple/transactions',
        data: {'signedTransaction': signedTransaction, 'paymentId': ?paymentId},
      );
      return readMap(FuelApi.unwrap(response.data, op: FuelOperation.checkout));
    } on DioException catch (e) {
      throw FuelErrorMapper.fromDio(e, op: FuelOperation.checkout);
    }
  }

  Future<Map<String, dynamic>?> payment(String paymentId) async => readMap(
    await _api.get('/payments/$paymentId', op: FuelOperation.checkout),
  );
}
