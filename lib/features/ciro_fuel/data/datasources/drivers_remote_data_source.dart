import 'package:injectable/injectable.dart';

import 'fuel_api.dart';
import 'fuel_error_mapper.dart';

/// `/driver-invitations`, `/owner-drivers` and the per-car driver removal
/// (API.md §5, §7, §8). The caller is the token's user: the inviting owner is
/// never sent.
@lazySingleton
class DriversRemoteDataSource {
  DriversRemoteDataSource(this._api);

  final FuelApi _api;

  /// `POST /driver-invitations` with `{ driver, car }`.
  Future<Map<String, dynamic>?> invite({
    required String driverId,
    required String carId,
  }) async {
    final data = await _api.post(
      '/driver-invitations',
      body: {'driver': driverId, 'car': carId},
      op: FuelOperation.invitation,
    );
    return data is Map<String, dynamic> ? data : null;
  }

  /// `PUT /driver-invitations/:id/accept` → the invitation.
  Future<void> accept(String id) =>
      _api.put('/driver-invitations/$id/accept', op: FuelOperation.invitation);

  Future<void> reject(String id) =>
      _api.put('/driver-invitations/$id/reject', op: FuelOperation.invitation);

  /// `DELETE /driver-invitations/:id`: withdraws a `sent` invitation.
  Future<void> cancel(String id) =>
      _api.delete('/driver-invitations/$id', op: FuelOperation.invitation);

  /// `GET /driver-invitations/me/received`, every page.
  Future<List<Map<String, dynamic>>> received() => _api.getAll(
    '/driver-invitations/me/received',
    op: FuelOperation.invitation,
  );

  /// `GET /driver-invitations/me/sent`, every page.
  Future<List<Map<String, dynamic>>> sent() =>
      _api.getAll('/driver-invitations/me/sent', op: FuelOperation.invitation);

  /// `GET /owner-drivers/me` → `{ driverIds }`, empty when there are none.
  Future<Map<String, dynamic>?> myDrivers() async {
    final data = await _api.get(
      '/owner-drivers/me',
      op: FuelOperation.invitation,
    );
    return data is Map<String, dynamic> ? data : null;
  }

  /// `DELETE /cars/:carId/drivers/:driverId` → the car.
  Future<Map<String, dynamic>?> removeDriver(
    String carId,
    String driverId,
  ) async {
    final data = await _api.delete(
      '/cars/$carId/drivers/$driverId',
      op: FuelOperation.invitation,
    );
    return data is Map<String, dynamic> ? data : null;
  }
}
