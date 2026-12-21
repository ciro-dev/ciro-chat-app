import 'package:injectable/injectable.dart';

import '../models/step_request_builder.dart';
import 'fuel_api.dart';
import 'fuel_error_mapper.dart';

/// `/payment-verification` (API.md §9). Returns the raw
/// `PaymentVerificationResponse` maps; the repository parses and caches.
/// There is no cancel route: a session the driver gives up just expires.
@lazySingleton
class SessionRemoteDataSource {
  SessionRemoteDataSource(this._api);

  final FuelApi _api;

  Future<Map<String, dynamic>> start({
    required String tagId,
    required double lat,
    required double lng,
  }) async => _map(
    await _api.post(
      '/payment-verification',
      body: {'nfcId': tagId, 'lat': lat, 'lng': lng},
      op: FuelOperation.start,
    ),
  );

  Future<Map<String, dynamic>> get(String id) async =>
      _map(await _api.get('/payment-verification/$id'));

  /// `GET /payment-verification/me`, the first page: my newest sessions as
  /// the driver, newest first.
  Future<List<Map<String, dynamic>>> recent({int limit = 10}) async =>
      (await _api.getPage('/payment-verification/me', limit: limit)).items;

  Future<Map<String, dynamic>> step(StepRequest r) async => _map(
    await _api.multipart(
      r.path,
      filePath: r.filePath,
      filename: r.filename,
      fields: r.fields,
      op: FuelOperation.step,
    ),
  );

  Future<Map<String, dynamic>> complete(String id) async => _map(
    await _api.post(
      '/payment-verification/$id/complete',
      op: FuelOperation.complete,
    ),
  );

  /// `POST /payment-verification/:id/manual-review` (§9.3): marks the
  /// session for the owner's review. Calling it again changes nothing.
  Future<Map<String, dynamic>> requestManualReview(
    String id,
    String reason,
  ) async => _map(
    await _api.post(
      '/payment-verification/$id/manual-review',
      body: {'reason': reason},
      op: FuelOperation.step,
    ),
  );

  /// `type` ∈ `dashboard-before` | `pump` | `dashboard-after` (§9.2).
  String imagePath(String id, String type) =>
      '/payment-verification/$id/images/$type';

  static Map<String, dynamic> _map(dynamic data) =>
      data is Map<String, dynamic> ? data : <String, dynamic>{};
}
