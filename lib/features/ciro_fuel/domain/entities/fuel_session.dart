import 'package:equatable/equatable.dart';

import 'car.dart';
import 'fuel_enums.dart';
import 'owner_review.dart';
import 'readings.dart';
import 'station.dart';

/// The transaction the server made when it accepted a session (B-02).
class SessionPaymentRef extends Equatable {
  const SessionPaymentRef({
    required this.transactionId,
    required this.status,
    this.failureReason,
    required this.amountHalalas,
  });

  final String transactionId;
  final PaymentStatus status;
  final PaymentFailureReason? failureReason;
  final int amountHalalas;

  @override
  List<Object?> get props => [
    transactionId,
    status,
    failureReason,
    amountHalalas,
  ];
}

/// A fueling session as the server holds it (data-model §3.4).
class FuelSession extends Equatable {
  const FuelSession({
    required this.id,
    required this.carId,
    required this.driverId,
    required this.stationId,
    required this.status,
    this.fuelType,
    this.litersMl,
    this.unitPriceMilli,
    this.totalHalalas,
    this.publishedPriceMilli,
    this.calculatedTotalHalalas,
    this.tankLevelMl,
    this.rejectionReasons = const [],
    this.carFuelTypeSnapshot,
    this.carTankCapacityMlSnapshot,
    this.carOwnerIdSnapshot,
    this.stationFuelTypesSnapshot,
    this.readings = SessionReadings.empty,
    this.payment,
    this.ownerWalletCoversFullTank = true,
    this.evidenceUploaded = const {},
    this.ownerReview,
    required this.createdAt,
    required this.updatedAt,
    this.completedAt,
  });

  final String id;
  final String carId;
  final String driverId;
  final String stationId;
  final SessionStatus status;
  final FuelType? fuelType;
  final int? litersMl;
  final int? unitPriceMilli;
  final int? totalHalalas;
  final int? publishedPriceMilli;
  final int? calculatedTotalHalalas;
  final int? tankLevelMl;
  final List<RejectionReason> rejectionReasons;
  final FuelType? carFuelTypeSnapshot;
  final int? carTankCapacityMlSnapshot;
  final String? carOwnerIdSnapshot;
  final Set<FuelType>? stationFuelTypesSnapshot;
  final SessionReadings readings;
  final SessionPaymentRef? payment;

  /// B-15, start response only. `true` (no hint) when the field is absent.
  final bool ownerWalletCoversFullTank;
  final Set<CaptureStep> evidenceUploaded;

  /// Set once the session was marked for the owner's review (API.md §9.3);
  /// `null` outside manual mode.
  final OwnerReview? ownerReview;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? completedAt;

  /// What the app shows next (data-model §5.1); `null` once the session is
  /// finished, rejected, expired or canceled.
  CaptureStep? get nextStep => switch (status) {
    SessionStatus.tagScanned => CaptureStep.dashboardBefore,
    SessionStatus.dashboardBeforeDone => CaptureStep.pump,
    SessionStatus.pumpDone => CaptureStep.dashboardAfter,
    _ => null,
  };

  /// The after step is done; only `complete` is left.
  bool get readyToComplete => status == SessionStatus.dashboardAfterDone;

  /// Waiting for the car owner to approve or reject a manual verification.
  bool get awaitingOwner => status == SessionStatus.manualReviewPending;

  /// Not decided yet. A manual review is open too: the owner's decision is
  /// still to come and the phone keeps the session to show it.
  bool get isOpen => switch (status) {
    SessionStatus.tagScanned ||
    SessionStatus.dashboardBeforeDone ||
    SessionStatus.pumpDone ||
    SessionStatus.dashboardAfterDone ||
    SessionStatus.manualReviewPending => true,
    _ => false,
  };

  bool get isFinal => !isOpen;

  /// Marked for the owner's review: a later suspected photo is accepted at
  /// once (FR-091).
  bool get markedForReview => ownerReview != null;

  FuelSession copyWith({
    SessionStatus? status,
    SessionPaymentRef? payment,
    SessionReadings? readings,
  }) => FuelSession(
    id: id,
    carId: carId,
    driverId: driverId,
    stationId: stationId,
    status: status ?? this.status,
    fuelType: fuelType,
    litersMl: litersMl,
    unitPriceMilli: unitPriceMilli,
    totalHalalas: totalHalalas,
    publishedPriceMilli: publishedPriceMilli,
    calculatedTotalHalalas: calculatedTotalHalalas,
    tankLevelMl: tankLevelMl,
    rejectionReasons: rejectionReasons,
    carFuelTypeSnapshot: carFuelTypeSnapshot,
    carTankCapacityMlSnapshot: carTankCapacityMlSnapshot,
    carOwnerIdSnapshot: carOwnerIdSnapshot,
    stationFuelTypesSnapshot: stationFuelTypesSnapshot,
    readings: readings ?? this.readings,
    payment: payment ?? this.payment,
    ownerWalletCoversFullTank: ownerWalletCoversFullTank,
    evidenceUploaded: evidenceUploaded,
    ownerReview: ownerReview,
    createdAt: createdAt,
    updatedAt: updatedAt,
    completedAt: completedAt,
  );

  @override
  List<Object?> get props => [
    id,
    carId,
    driverId,
    stationId,
    status,
    fuelType,
    litersMl,
    unitPriceMilli,
    totalHalalas,
    publishedPriceMilli,
    calculatedTotalHalalas,
    tankLevelMl,
    rejectionReasons,
    carFuelTypeSnapshot,
    carTankCapacityMlSnapshot,
    carOwnerIdSnapshot,
    stationFuelTypesSnapshot,
    readings,
    payment,
    ownerWalletCoversFullTank,
    evidenceUploaded,
    ownerReview,
    createdAt,
    updatedAt,
    completedAt,
  ];
}

/// The result of starting a session plus what the header shows (FR-012).
class StartedSession extends Equatable {
  const StartedSession({
    required this.session,
    this.car,
    this.station,
    this.tankLevelBeforeMl,
    this.startId,
  });

  final FuelSession session;

  /// From the cache or `GET /cars/:id`; `null` shows an id-only header.
  final Car? car;
  final Station? station;

  /// The tank level the driver picked at step 1, kept on this phone until
  /// step 3 sends it as `currentTankLevelLiters` (API.md §9.2). `null` when
  /// it was not picked on this phone: step 3 then asks for it.
  final int? tankLevelBeforeMl;

  /// The normalized tag UID or car QR id that started the session, for the
  /// step 1 Ciro code check (R38). **Memory only**: never stored, never
  /// shown, never logged (G-38); `null` after a restart.
  final String? startId;

  /// The car's owner is the one driving: their own money (FR-091). The
  /// server's owner snapshot wins over the cached car.
  bool get drivenByOwner {
    final owner = session.carOwnerIdSnapshot ?? car?.ownerId;
    return owner != null && owner == session.driverId;
  }

  StartedSession copyWith({
    FuelSession? session,
    int? tankLevelBeforeMl,
    String? startId,
  }) => StartedSession(
    session: session ?? this.session,
    car: car,
    station: station,
    tankLevelBeforeMl: tankLevelBeforeMl ?? this.tankLevelBeforeMl,
    startId: startId ?? this.startId,
  );

  @override
  List<Object?> get props => [
    session,
    car,
    station,
    tankLevelBeforeMl,
    startId,
  ];

  /// Never prints [startId] (G-38).
  @override
  String toString() =>
      'StartedSession(${session.id}, ${session.status.name}, '
      'startId: ${startId == null ? 'none' : 'kept'})';
}
