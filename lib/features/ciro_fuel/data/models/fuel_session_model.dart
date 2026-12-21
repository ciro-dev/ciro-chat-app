import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../domain/entities/car.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_session.dart';
import '../../domain/entities/fuel_transaction.dart';
import '../../domain/entities/owner_review.dart';
import '../../domain/entities/readings.dart';
import '../../domain/entities/station.dart';
import 'car_model.dart';
import 'fuel_enum_codec.dart';
import 'fuel_json.dart';
import 'fuel_units.dart';
import 'station_model.dart';

/// `PaymentVerificationResponseDto` ↔ [FuelSession] and the
/// `fuel_active_session` row (contracts/rest-api.md §1.9, data-model §2).
class FuelSessionModel {
  FuelSessionModel._();

  static final _epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  /// `null` for a body with no id or a status this app doesn't know: such a
  /// session can't be shown, and a log line says why.
  static FuelSession? fromJson(Map<String, dynamic> json) {
    final id = readStringOrNull(json['id']);
    final status = FuelEnumCodec.sessionStatus(json['status']);
    if (id == null || status == null) {
      debugPrint(
        '[FuelSessionModel] unusable session: id=$id status=${json['status']}',
      );
      return null;
    }
    final liters = readNum(json['liters']);
    final price = readNum(json['unitPrice']);
    final total = readNum(json['totalAmount']);
    final published = readNum(json['authoritativeUnitPrice']);
    final calculated = readNum(json['calculatedTotalAmount']);
    final level = readNum(json['currentTankLevelLiters']);
    final tank = readNum(json['carTankCapacitySnapshot']);
    final stationTypes = json['stationFuelTypesSnapshot'];

    return FuelSession(
      id: id,
      carId: readString(json['carId']),
      driverId: readString(json['driverId']),
      stationId: readString(json['stationId']),
      status: status,
      fuelType: FuelEnumCodec.fuelType(json['fuelType']),
      litersMl: liters == null ? null : FuelUnits.mlFromLiters(liters),
      unitPriceMilli: price == null ? null : FuelUnits.milliFromSar(price),
      totalHalalas: total == null ? null : FuelUnits.halalasFromSar(total),
      publishedPriceMilli: published == null
          ? null
          : FuelUnits.milliFromSar(published),
      calculatedTotalHalalas: calculated == null
          ? null
          : FuelUnits.halalasFromSar(calculated),
      tankLevelMl: level == null ? null : FuelUnits.mlFromLiters(level),
      rejectionReasons: readStringList(
        json['rejectionReasons'],
      ).map(FuelEnumCodec.rejection).whereType<RejectionReason>().toList(),
      carFuelTypeSnapshot: FuelEnumCodec.fuelType(json['carFuelTypeSnapshot']),
      carTankCapacityMlSnapshot: tank == null
          ? null
          : FuelUnits.mlFromLiters(tank),
      carOwnerIdSnapshot: readStringOrNull(json['carOwnerIdSnapshot']),
      stationFuelTypesSnapshot: stationTypes is List
          ? readStringList(
              stationTypes,
            ).map(FuelEnumCodec.fuelType).whereType<FuelType>().toSet()
          : null,
      readings: readingsFrom(json),
      payment: _payment(readMap(json['fuelTransaction'])),
      ownerWalletCoversFullTank: readBool(
        json['ownerWalletCoversFullTank'],
        true,
      ),
      evidenceUploaded: {
        if (readStringOrNull(json['carDashboardImageBefore']) != null)
          CaptureStep.dashboardBefore,
        if (readStringOrNull(json['pumper_image']) != null) CaptureStep.pump,
        if (readStringOrNull(json['carDashboardImageAfter']) != null)
          CaptureStep.dashboardAfter,
      },
      ownerReview: _review(readMap(json['manualReview'])),
      createdAt: readDate(json['createdAt']) ?? _epoch,
      updatedAt: readDate(json['updatedAt']) ?? _epoch,
      completedAt: readDate(json['completedAt']),
    );
  }

  /// `manualReview` (API.md §9.3); `null` without `requestedAt`.
  static OwnerReview? _review(Map<String, dynamic>? m) {
    if (m == null) return null;
    final requested = readDate(m['requestedAt']);
    if (requested == null) return null;
    final liters = readNum(m['approvedLiters']);
    return OwnerReview(
      requestedAt: requested,
      reason: readStringOrNull(m['reason']),
      expiresAt: readDate(m['expiresAt']),
      decidedAt: readDate(m['decidedAt']),
      approvedLitersMl: liters == null ? null : FuelUnits.mlFromLiters(liters),
      note: readStringOrNull(m['note']),
    );
  }

  static DashboardReading? _dashboard(Map<String, dynamic>? m) {
    if (m == null) return null;
    final odo = readNum(m['odometerKm']);
    if (odo == null) return null;
    return DashboardReading(
      odometerKm: odo.toInt(),
      dteKm: readNum(m['distanceToEmptyKm'])?.toInt(),
      qrValue: readStringOrNull(m['dashboardQrValue']),
    );
  }

  /// `readings`, `skipped` and `pumpEnteredByOwnerAt` of a session or a
  /// transaction detail.
  static SessionReadings readingsFrom(Map<String, dynamic> json) {
    final r = readMap(json['readings']);
    final skipped = readMap(json['skipped']);
    final before = _dashboard(readMap(r?['before']));
    final after = _dashboard(readMap(r?['after']));
    final skippedBefore = readDate(skipped?['beforeAt']);
    final skippedAfter = readDate(skipped?['afterAt']);
    final pumpEntered = readDate(json['pumpEnteredByOwnerAt']);
    if (before == null &&
        after == null &&
        skippedBefore == null &&
        skippedAfter == null &&
        pumpEntered == null) {
      return SessionReadings.empty;
    }
    return SessionReadings(
      before: before,
      after: after,
      beforeSkipped: skippedBefore != null,
      afterSkipped: skippedAfter != null,
      pumpEnteredByOwner: pumpEntered != null,
      skippedBeforeAt: skippedBefore,
      skippedAfterAt: skippedAfter,
      pumpEnteredAt: pumpEntered,
    );
  }

  static SessionPaymentRef? _payment(Map<String, dynamic>? m) {
    if (m == null) return null;
    final id = readStringOrNull(m['id']);
    final status = FuelEnumCodec.paymentStatus(m['status']);
    if (id == null || status == null) return null;
    final paid = readNum(m['amountPaid']);
    return SessionPaymentRef(
      transactionId: id,
      status: status,
      failureReason: status == PaymentStatus.failed
          ? FuelEnumCodec.failureReason(m['failureReason']) ??
                PaymentFailureReason.unknown
          : FuelEnumCodec.failureReason(m['failureReason']),
      amountHalalas: paid == null ? 0 : FuelUnits.halalasFromSar(paid),
    );
  }

  /// The `fuel_transactions` row for an accepted session (filled from the
  /// session's car, driver, station, fuel type, liters and owner snapshot),
  /// or `null` while the server hasn't made a transaction yet.
  static FuelTransaction? transactionOf(FuelSession s) {
    final p = s.payment;
    final fuel = s.fuelType ?? s.carFuelTypeSnapshot;
    final owner = s.carOwnerIdSnapshot;
    if (p == null || fuel == null || owner == null) return null;
    return FuelTransaction(
      id: p.transactionId,
      ownerId: owner,
      carId: s.carId,
      driverId: s.driverId,
      stationId: s.stationId,
      verificationId: s.id,
      fuelType: fuel,
      amountHalalas: p.amountHalalas,
      litersMl: s.litersMl ?? 0,
      status: p.status,
      failureReason: p.failureReason,
      createdAt: s.completedAt ?? s.updatedAt,
      updatedAt: s.updatedAt,
    );
  }

  static Map<String, Object?> transactionToRow(
    FuelTransaction t, {
    DateTime? syncedAt,
  }) => {
    'id': t.id,
    'owner_id': t.ownerId,
    'car_id': t.carId,
    'driver_id': t.driverId,
    'station_id': t.stationId,
    'verification_id': t.verificationId,
    'fuel_type': FuelEnumCodec.fuelTypeToWire(t.fuelType),
    'amount_halalas': t.amountHalalas,
    'liters_ml': t.litersMl,
    'status': FuelEnumCodec.paymentStatusToWire(t.status),
    'failure_reason': switch (t.failureReason) {
      PaymentFailureReason.insufficientBalance => 'insufficient_balance',
      PaymentFailureReason.transferError => 'transfer_error',
      PaymentFailureReason.unknown => 'unknown',
      null => null,
    },
    'created_at': t.createdAt.toUtc().toIso8601String(),
    'updated_at': t.updatedAt.toUtc().toIso8601String(),
    'synced_at': (syncedAt ?? DateTime.now()).millisecondsSinceEpoch,
  };

  /// The `fuel_active_session` row. The whole server response is kept in
  /// `accepted_readings_json` (values the server accepted, display only), so
  /// a session reads back offline exactly as the server sent it.
  static Map<String, Object?> toActiveRow(
    Map<String, dynamic> rawResponse,
    FuelSession session, {
    required Car? car,
    required Station? station,
    required bool startedByOwner,
    int? tankLevelBeforeMl,
    String? beforeReadingJson,
    DateTime? savedAt,
  }) => {
    'id': session.id,
    'car_json': jsonEncode(
      car == null ? <String, Object?>{} : CarModel.toRow(car),
    ),
    'station_json': jsonEncode(
      station == null ? <String, Object?>{} : StationModel.toCacheJson(station),
    ),
    'status': FuelEnumCodec.sessionStatusToWire(session.status),
    'server_updated_at': session.updatedAt.toUtc().toIso8601String(),
    'accepted_readings_json': jsonEncode(rawResponse),
    'started_by_owner': startedByOwner ? 1 : 0,
    'saved_at': (savedAt ?? DateTime.now()).millisecondsSinceEpoch,
    'tank_level_before_ml': tankLevelBeforeMl,
    'before_reading_json': beforeReadingJson,
  };

  /// The step 1 values this phone sent, for `before_reading_json` (R40):
  /// whether a Ciro code was read and whether it matched, never the code
  /// itself (G-38), and the gauge the camera read (FR-048, data-model §8).
  static String encodeBeforeReading(DashboardReading r) => jsonEncode({
    'odometerKm': r.odometerKm,
    'dteKm': ?r.dteKm,
    'gaugeEighths': ?r.gauge?.eighths,
    'qrRead': r.ciroCodeRead,
    'ciroCodeMatches': ?r.ciroCodeMatches,
  });

  static DashboardReading? _decodeBeforeReading(Object? raw) {
    if (raw is! String) return null;
    try {
      final m = readMap(jsonDecode(raw));
      final odo = readNum(m?['odometerKm']);
      if (m == null || odo == null) return null;
      final eighths = readNum(m['gaugeEighths'])?.toInt();
      return DashboardReading(
        odometerKm: odo.toInt(),
        dteKm: readNum(m['dteKm'])?.toInt(),
        gauge: eighths != null && eighths >= 0 && eighths <= 8
            ? GaugeLevel(eighths)
            : null,
        qrRead: m['qrRead'] == true,
        ciroCodeMatches: m['ciroCodeMatches'] is bool
            ? m['ciroCodeMatches'] as bool
            : null,
      );
    } on FormatException {
      return null;
    }
  }

  /// The server's step 1 reading, or this phone's when the server sent none.
  static FuelSession _withSavedBefore(FuelSession s, Object? raw) {
    final r = s.readings;
    if (r.before != null) return s;
    final saved = _decodeBeforeReading(raw);
    if (saved == null) return s;
    return s.copyWith(
      readings: SessionReadings(
        before: saved,
        after: r.after,
        beforeSkipped: r.beforeSkipped,
        afterSkipped: r.afterSkipped,
        pumpEnteredByOwner: r.pumpEnteredByOwner,
        skippedBeforeAt: r.skippedBeforeAt,
        skippedAfterAt: r.skippedAfterAt,
        pumpEnteredAt: r.pumpEnteredAt,
      ),
    );
  }

  static StartedSession? fromActiveRow(Map<String, Object?> row) {
    final raw = row['accepted_readings_json'];
    if (raw is! String) return null;
    final parsed = fromJson(readMap(jsonDecode(raw)) ?? const {});
    if (parsed == null) return null;
    final session = _withSavedBefore(parsed, row['before_reading_json']);
    final carMap = readMap(jsonDecode(row['car_json']! as String));
    final stationMap = readMap(jsonDecode(row['station_json']! as String));
    return StartedSession(
      session: session,
      car: carMap == null || carMap.isEmpty ? null : CarModel.fromRow(carMap),
      station: stationMap == null || stationMap.isEmpty
          ? null
          : StationModel.fromJson(stationMap),
      tankLevelBeforeMl: tankLevelBeforeMl(row),
    );
  }

  static int? tankLevelBeforeMl(Map<String, Object?> row) =>
      (row['tank_level_before_ml'] as num?)?.toInt();

  static FuelTransaction? transactionFromRow(Map<String, Object?> r) {
    final fuel = FuelEnumCodec.fuelType(r['fuel_type']);
    final status = FuelEnumCodec.paymentStatus(r['status']);
    if (fuel == null || status == null) return null;
    final reason = r['failure_reason'] as String?;
    return FuelTransaction(
      id: r['id']! as String,
      ownerId: r['owner_id']! as String,
      carId: r['car_id']! as String,
      driverId: r['driver_id']! as String,
      stationId: r['station_id']! as String,
      verificationId: r['verification_id']! as String,
      fuelType: fuel,
      amountHalalas: r['amount_halalas']! as int,
      litersMl: r['liters_ml']! as int,
      status: status,
      failureReason: reason == null
          ? null
          : FuelEnumCodec.failureReason(reason),
      createdAt: DateTime.tryParse(r['created_at']! as String) ?? _epoch,
      updatedAt: DateTime.tryParse(r['updated_at']! as String) ?? _epoch,
    );
  }

  static bool startedByOwner(Map<String, Object?> row) =>
      row['started_by_owner'] == 1;
}
