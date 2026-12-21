import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/car.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/fuel_session.dart';
import '../../domain/entities/fuel_transaction.dart';
import '../../domain/entities/readings.dart';
import '../../domain/entities/station.dart';
import '../../domain/repositories/fuel_session_repository.dart';
import '../../domain/rules/payment_status_order.dart';
import '../../domain/rules/review_reason.dart';
import '../datasources/cars_remote_data_source.dart';
import '../datasources/fuel_local_data_source.dart';
import '../datasources/session_remote_data_source.dart';
import '../datasources/stations_remote_data_source.dart';
import '../datasources/transactions_remote_data_source.dart';
import '../models/car_model.dart';
import '../models/fuel_json.dart';
import '../models/fuel_session_model.dart';
import '../models/fuel_transaction_model.dart';
import '../models/station_model.dart';
import '../models/step_request_builder.dart';

@LazySingleton(as: FuelSessionRepository)
class FuelSessionRepositoryImpl implements FuelSessionRepository {
  FuelSessionRepositoryImpl(
    this._remote,
    this._stations,
    this._cars,
    this._local,
    this._transactions,
  );

  final SessionRemoteDataSource _remote;
  final StationsRemoteDataSource _stations;
  final CarsRemoteDataSource _cars;
  final FuelLocalDataSource _local;
  final TransactionsRemoteDataSource _transactions;

  /// The tag UID or car QR id that started [_startSessionId], for the step 1
  /// Ciro code check (R38). Memory only: never written, never logged (G-38).
  String? _startId;
  String? _startSessionId;

  // ── writes: online only ────────────────────────────────────────────────

  @override
  Future<Either<FuelFailure, StartedSession>> start({
    required String tagId,
    required double lat,
    required double lng,
  }) => _guard(null, () async {
    final raw = await _remote.start(tagId: tagId, lat: lat, lng: lng);
    final session = FuelSessionModel.fromJson(raw);
    if (session == null) throw const FuelFailure(FuelErrorCode.unknown);
    final car = await _carFor(session);
    final station = await _stationFor(session.stationId);
    final startedByOwner = car != null && car.ownerId == session.driverId;
    await _persist(
      raw,
      session,
      car: car,
      station: station,
      startedByOwner: startedByOwner,
    );
    _startSessionId = session.id;
    _startId = tagId;
    return StartedSession(
      session: session,
      car: car,
      station: station,
      startId: tagId,
    );
  });

  @override
  Future<Either<FuelFailure, FuelSession>> sendDashboardBefore(
    String id,
    DashboardReading reading,
    EvidencePhoto evidence,
  ) => _step(
    id,
    evidence,
    () => StepRequestBuilder.dashboardBefore(id, evidence),
    beforeReading: reading,
  );

  @override
  Future<Either<FuelFailure, FuelSession>> sendPumpReading(
    String id,
    PumpReading reading,
    FuelType carFuelType,
    EvidencePhoto evidence,
  ) => _step(
    id,
    evidence,
    () => StepRequestBuilder.pumpReading(id, reading, carFuelType, evidence),
  );

  @override
  Future<Either<FuelFailure, FuelSession>> sendDashboardAfter(
    String id,
    DashboardReading reading,
    int tankLevelBeforeMl,
    EvidencePhoto evidence,
  ) => _step(
    id,
    evidence,
    () => StepRequestBuilder.dashboardAfter(id, tankLevelBeforeMl, evidence),
  );

  @override
  Future<void> saveTankLevelBefore(String id, int levelMl) async {
    final row = await _local.readActiveSession();
    if (row == null || row['id'] != id) return;
    await _local.saveActiveSession({...row, 'tank_level_before_ml': levelMl});
  }

  Future<Either<FuelFailure, FuelSession>> _step(
    String id,
    EvidencePhoto evidence,
    StepRequest Function() build, {
    DashboardReading? beforeReading,
  }) => _guard(id, () async {
    final request = build(); // throws before any request for a bad price
    final raw = await _remote.step(request);
    final session = await _save(
      id,
      raw,
      beforeReadingJson: beforeReading == null
          ? null
          : FuelSessionModel.encodeBeforeReading(beforeReading),
    );
    await _deleteFile(evidence.filePath);
    return session;
  });

  @override
  Future<Either<FuelFailure, FuelSession>> complete(String id) =>
      _guard(id, () async {
        final session = await _save(id, await _remote.complete(id));
        await _syncPayment(session);
        return session;
      });

  @override
  Future<Either<FuelFailure, FuelSession>> requestOwnerReview(
    String id,
    CaptureStep step,
  ) => _guard(
    id,
    () async => _save(
      id,
      await _remote.requestManualReview(id, ReviewReason.encode(step)),
    ),
  );

  /// Local only: there is no cancel route (API.md §9).
  @override
  Future<Either<FuelFailure, FuelSession>> cancel(String id) =>
      _guard(null, () async {
        final cached = await _compose(id);
        await releaseSession(id);
        if (cached == null) throw const FuelFailure(FuelErrorCode.notFound);
        return cached.session.copyWith(status: SessionStatus.canceled);
      });

  // ── reads: network → cache → stream ────────────────────────────────────

  @override
  Future<Either<FuelFailure, FuelSession>> refreshSession(String id) =>
      _guard(id, () async {
        final session = await _save(id, await _remote.get(id));
        await _syncPayment(session);
        return session;
      });

  @override
  Future<Either<FuelFailure, FuelSession>> loadSession(String id) =>
      _guard(null, () async {
        final session = FuelSessionModel.fromJson(await _remote.get(id));
        if (session == null) throw const FuelFailure(FuelErrorCode.unknown);
        return session;
      });

  @override
  Future<Either<FuelFailure, StartedSession?>> restoreActive() =>
      _guard(null, () async {
        // Only the newest session counts: an older one still open was
        // abandoned and is about to expire.
        final recent = await _remote.recent(limit: 1);
        final raw = recent.isEmpty ? null : recent.first;
        final session = raw == null ? null : FuelSessionModel.fromJson(raw);
        if (raw == null || session == null || !session.isOpen) {
          await _local.clearActiveSession();
          return null;
        }
        await _save(session.id, raw);
        return _compose(session.id);
      });

  @override
  Future<StartedSession?> cachedActive() async {
    final row = await _local.readActiveSession();
    return row == null ? null : _composeRow(row);
  }

  @override
  Stream<StartedSession?> watchSession(String id) {
    late final StreamController<StartedSession?> controller;
    StreamSubscription<FuelTable>? sub;
    StartedSession? last;
    var first = true;
    var chain = Future<void>.value();

    Future<void> emitCurrent() async {
      final value = await _compose(id);
      if (controller.isClosed) return;
      if (first || value != last) {
        first = false;
        last = value;
        controller.add(value);
      }
    }

    controller = StreamController<StartedSession?>(
      onListen: () {
        sub = _local.changes
            .where(
              (t) =>
                  t == FuelTable.activeSession || t == FuelTable.transactions,
            )
            .listen((_) => chain = chain.then((_) => emitCurrent()));
        chain = chain.then((_) => emitCurrent());
      },
      onCancel: () => sub?.cancel(),
    );
    return controller.stream;
  }

  @override
  Future<void> releaseSession(String id) async {
    if (_startSessionId == id) {
      _startSessionId = null;
      _startId = null;
    }
    final row = await _local.readActiveSession();
    if (row != null && row['id'] == id) await _local.clearActiveSession();
  }

  // ── internals ──────────────────────────────────────────────────────────

  /// Runs [body] and turns a [FuelFailure] into `Left`. A 404 or 410 on a
  /// session clears the remembered session at once.
  Future<Either<FuelFailure, T>> _guard<T>(
    String? id,
    Future<T> Function() body,
  ) async {
    try {
      return right(await body());
    } on FuelFailure catch (f) {
      if (id != null &&
          (f.code == FuelErrorCode.sessionExpired ||
              f.code == FuelErrorCode.notFound)) {
        await releaseSession(id);
      }
      return left(f);
    }
  }

  /// Parses a server response, writes it (with its transaction), and returns
  /// it. The step 1 reading saved on this phone is kept, or replaced by
  /// [beforeReadingJson] (R40).
  Future<FuelSession> _save(
    String id,
    Map<String, dynamic> raw, {
    String? beforeReadingJson,
  }) async {
    final session = FuelSessionModel.fromJson(raw);
    if (session == null) throw const FuelFailure(FuelErrorCode.unknown);
    final row = await _local.readActiveSession();
    final same = row != null && row['id'] == session.id;
    final existing = same ? FuelSessionModel.fromActiveRow(row) : null;
    final car = existing?.car ?? await _carFor(session);
    final station = existing?.station ?? await _stationFor(session.stationId);
    final startedByOwner = same
        ? FuelSessionModel.startedByOwner(row)
        : (car != null && car.ownerId == session.driverId);
    await _persist(
      raw,
      session,
      car: car,
      station: station,
      startedByOwner: startedByOwner,
      tankLevelBeforeMl: same ? FuelSessionModel.tankLevelBeforeMl(row) : null,
      beforeReadingJson:
          beforeReadingJson ??
          (same ? row['before_reading_json'] as String? : null),
    );
    return session;
  }

  /// An accepted session's payment is its transaction, found by
  /// `paymentVerificationId` among the fuel I drove (API.md §10, §11.1). Best
  /// effort: a failure leaves the cached payment as it was.
  Future<void> _syncPayment(FuelSession session) async {
    if (session.status != SessionStatus.accepted) return;
    try {
      for (final json in await _transactions.recentDriven()) {
        if (readString(json['paymentVerificationId']) != session.id) continue;
        final tx = FuelTransactionModel.fromJson(json);
        if (tx != null) await _storeTransaction(tx);
        return;
      }
    } on FuelFailure catch (f) {
      debugPrint('[FuelSessionRepository] payment lookup: ${f.code.name}');
    }
  }

  Future<void> _persist(
    Map<String, dynamic> raw,
    FuelSession session, {
    required Car? car,
    required Station? station,
    required bool startedByOwner,
    int? tankLevelBeforeMl,
    String? beforeReadingJson,
  }) async {
    // A session that is over for good is not remembered (FR-056).
    if (session.status == SessionStatus.expired ||
        session.status == SessionStatus.canceled) {
      await releaseSession(session.id);
      return;
    }
    await _local.saveActiveSession(
      FuelSessionModel.toActiveRow(
        raw,
        session,
        car: car,
        station: station,
        startedByOwner: startedByOwner,
        tankLevelBeforeMl: tankLevelBeforeMl,
        beforeReadingJson: beforeReadingJson,
      ),
    );
    final tx = FuelSessionModel.transactionOf(session);
    if (tx != null) await _storeTransaction(tx);
  }

  /// Writes the session's transaction; statuses only move forward
  /// (constitution II).
  Future<void> _storeTransaction(FuelTransaction tx) async {
    final old = await _local.read(
      FuelTable.transactions,
      where: 'verification_id = ?',
      whereArgs: [tx.verificationId],
    );
    final oldTx = old.isEmpty
        ? null
        : FuelSessionModel.transactionFromRow(old.first);
    if (oldTx != null && !canReplacePaymentStatus(oldTx.status, tx.status)) {
      return;
    }
    await _local.replace(
      FuelTable.transactions,
      [FuelSessionModel.transactionToRow(tx)],
      where: 'verification_id = ?',
      whereArgs: [tx.verificationId],
    );
  }

  Future<StartedSession?> _compose(String id) async {
    final row = await _local.readActiveSession();
    if (row == null || row['id'] != id) return null;
    return _composeRow(row);
  }

  Future<StartedSession?> _composeRow(Map<String, Object?> row) async {
    final parsed = FuelSessionModel.fromActiveRow(row);
    if (parsed == null) return null;
    final started = _startSessionId == parsed.session.id
        ? parsed.copyWith(startId: _startId)
        : parsed;
    final txRows = await _local.read(
      FuelTable.transactions,
      where: 'verification_id = ?',
      whereArgs: [started.session.id],
    );
    if (txRows.isEmpty) return started;
    final tx = FuelSessionModel.transactionFromRow(txRows.first);
    if (tx == null) return started;
    final held = started.session.payment;
    final status = promotePaymentStatus(held?.status, tx.status);
    final cacheWins = status == tx.status;
    return started.copyWith(
      session: started.session.copyWith(
        payment: SessionPaymentRef(
          transactionId: tx.id,
          status: status,
          failureReason: cacheWins ? tx.failureReason : held?.failureReason,
          amountHalalas: tx.amountHalalas,
        ),
      ),
    );
  }

  /// The car for the header: `fuel_cars` cache, then `GET /cars/:id`, else null.
  Future<Car?> _carFor(FuelSession session) async {
    try {
      final rows = await _local.read(
        FuelTable.cars,
        where: 'id = ?',
        whereArgs: [session.carId],
      );
      if (rows.isNotEmpty) return CarModel.fromRow(rows.first);
    } catch (e) {
      debugPrint('[FuelSessionRepository] car cache: $e');
    }
    try {
      final json = await _cars.getCar(session.carId);
      if (json == null) return null;
      final isOwner = json['ownerId']?.toString() == session.driverId;
      return CarModel.fromJson(
        json,
        relation: isOwner ? CarRelation.owner : CarRelation.driver,
      );
    } catch (e) {
      debugPrint('[FuelSessionRepository] car fetch: $e');
      return null;
    }
  }

  Future<Station?> _stationFor(String stationId) async {
    try {
      final rows = await _local.read(
        FuelTable.stations,
        where: 'id = ?',
        whereArgs: [stationId],
      );
      if (rows.isNotEmpty) return StationModel.fromRow(rows.first);
    } catch (e) {
      debugPrint('[FuelSessionRepository] station cache: $e');
    }
    try {
      final json = await _stations.station(stationId);
      return json == null ? null : StationModel.fromJson(json);
    } catch (e) {
      debugPrint('[FuelSessionRepository] station fetch: $e');
      return null;
    }
  }

  Future<void> _deleteFile(String path) async {
    try {
      final f = File(path);
      if (f.existsSync()) await f.delete();
    } catch (e) {
      debugPrint('[FuelSessionRepository] evidence delete: $e');
    }
  }
}
