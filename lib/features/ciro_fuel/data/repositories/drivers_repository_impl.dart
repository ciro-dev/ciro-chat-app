import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/driver_invitation.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/person.dart';
import '../../domain/repositories/cars_repository.dart';
import '../../domain/repositories/drivers_repository.dart';
import '../datasources/drivers_remote_data_source.dart';
import '../datasources/fuel_local_data_source.dart';
import '../models/car_model.dart';
import '../models/driver_invitation_model.dart';
import '../models/owner_drivers_model.dart';
import 'table_watch.dart';

@LazySingleton(as: DriversRepository)
class DriversRepositoryImpl implements DriversRepository {
  DriversRepositoryImpl(this._remote, this._local, this._cars);

  final DriversRemoteDataSource _remote;
  final FuelLocalDataSource _local;
  final CarsRepository _cars;

  static const String syncKey = 'invitations';

  // ── reads: the cache ──────────────────────────────────────────────────

  Stream<List<DriverInvitation>> _watch(InvitationDirection d) =>
      watchTable(_local, FuelTable.invitations, () async {
        final rows = await _local.read(
          FuelTable.invitations,
          where: 'direction = ?',
          whereArgs: [d.name],
          orderBy: 'created_at DESC',
        );
        return rows.map(DriverInvitationModel.fromRow).toList();
      });

  @override
  Stream<List<DriverInvitation>> watchReceived() =>
      _watch(InvitationDirection.received);

  @override
  Stream<List<DriverInvitation>> watchSent() =>
      _watch(InvitationDirection.sent);

  @override
  Stream<Map<String, Person>> watchPeople() =>
      watchTable(_local, FuelTable.people, () async {
        final rows = await _local.read(FuelTable.people);
        return {
          for (final r in rows)
            r['id']! as String: Person(
              id: r['id']! as String,
              name: r['name'] as String?,
              avatarUrl: r['avatar_url'] as String?,
            ),
        };
      });

  // ── refresh ───────────────────────────────────────────────────────────

  @override
  Future<Either<FuelFailure, Unit>> refreshInvitations() => _guard(() async {
    final received = [
      for (final j in await _remote.received())
        DriverInvitationModel.fromJson(
          j,
          direction: InvitationDirection.received,
        ),
    ];
    final sent = [
      for (final j in await _remote.sent())
        DriverInvitationModel.fromJson(j, direction: InvitationDirection.sent),
    ];
    await _local.replace(FuelTable.invitations, [
      for (final i in [...received, ...sent]) DriverInvitationModel.toRow(i),
    ]);
    await _storePeople([...received, ...sent]);
    await _local.markSynced(syncKey);
    return unit;
  });

  Future<void> _storePeople(Iterable<DriverInvitation> list) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final rows = <String, Map<String, Object?>>{};
    for (final i in list) {
      final p = i.counterpart;
      if (p == null || p.id.isEmpty) continue;
      rows[p.id] = {
        'id': p.id,
        'name': p.name,
        'avatar_url': p.avatarUrl,
        'synced_at': now,
      };
    }
    await _local.upsert(FuelTable.people, rows.values.toList());
  }

  // ── writes: the server first ──────────────────────────────────────────

  @override
  Future<Either<FuelFailure, DriverInvitation>> invite({
    required String carId,
    required String driverId,
  }) => _guard(() async {
    // The inviting owner is the caller (API.md §7): never sent.
    final raw = await _remote.invite(driverId: driverId, carId: carId);
    if (raw == null) throw const FuelFailure(FuelErrorCode.unknown);
    final created = DriverInvitationModel.fromJson(
      raw,
      direction: InvitationDirection.sent,
    );
    await _local.upsert(FuelTable.invitations, [
      DriverInvitationModel.toRow(created),
    ]);
    await _tryRefresh();
    return created;
  });

  @override
  Future<Either<FuelFailure, Unit>> accept(String invitationId) =>
      _answer(invitationId, accept: true);

  @override
  Future<Either<FuelFailure, Unit>> reject(String invitationId) =>
      _answer(invitationId, accept: false);

  Future<Either<FuelFailure, Unit>> _answer(
    String id, {
    required bool accept,
  }) => _guard(() async {
    try {
      accept ? await _remote.accept(id) : await _remote.reject(id);
    } on FuelFailure catch (f) {
      // Someone answered first (another phone): show the real state.
      if (f.code == FuelErrorCode.inviteAnswered) await _tryRefresh();
      rethrow;
    }
    await _tryRefresh();
    if (accept) await _cars.refreshDrivingCars();
    return unit;
  });

  @override
  Future<Either<FuelFailure, Unit>> cancel(String invitationId) =>
      _guard(() async {
        await _remote.cancel(invitationId);
        await _local.delete(
          FuelTable.invitations,
          where: 'id = ?',
          whereArgs: [invitationId],
        );
        return unit;
      });

  @override
  Future<Either<FuelFailure, Unit>> removeDriver({
    required String carId,
    required String driverId,
  }) => _guard(() async {
    await _remote.removeDriver(carId, driverId);
    final rows = await _local.read(
      FuelTable.cars,
      where: 'id = ?',
      whereArgs: [carId],
    );
    if (rows.isNotEmpty) {
      final car = CarModel.fromRow(rows.first);
      await _local.upsert(FuelTable.cars, [
        CarModel.toRow(
          car.copyWith(
            driverIds: [
              for (final d in car.driverIds)
                if (d != driverId) d,
            ],
          ),
        ),
      ]);
    }
    return unit;
  });

  @override
  Future<Either<FuelFailure, List<String>>> ownerDriverIds() =>
      _guard(() async {
        // `GET /owner-drivers/me` answers `{ driverIds: [] }` when there are
        // none; a 404 from an older server means the same.
        try {
          final json = await _remote.myDrivers();
          return json == null ? <String>[] : OwnerDriversModel.driverIds(json);
        } on FuelFailure catch (f) {
          if (f.code == FuelErrorCode.notFound) return <String>[];
          rethrow;
        }
      });

  Future<void> _tryRefresh() async {
    try {
      await refreshInvitations();
    } catch (_) {}
  }

  Future<Either<FuelFailure, T>> _guard<T>(Future<T> Function() body) async {
    try {
      return right(await body());
    } on FuelFailure catch (f) {
      return left(f);
    }
  }
}
