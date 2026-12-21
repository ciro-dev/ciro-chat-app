enum FuelType { gasoline91, gasoline95, gasoline98, diesel, kerosene }

enum VehicleCategory {
  sedan,
  suv,
  crossover,
  pickupTruck,
  hatchback,
  coupe,
  minivan,
  commercialVan,
  truck,
}

enum OwnershipCategory { private, family, business }

enum CarRelation { owner, driver }

enum SessionStatus {
  tagScanned,
  dashboardBeforeDone,
  pumpDone,
  dashboardAfterDone,

  /// The driver asked for manual verification and finished: the car owner
  /// has 10 minutes to approve or reject (API.md §9.3).
  manualReviewPending,
  accepted,
  rejected,
  expired,
  canceled,
}

enum RejectionReason {
  carFuelTypeMismatch,
  stationFuelTypeUnsupported,
  litersExceedTank,

  /// Liters above `capacity - level before + 5% of capacity`.
  litersExceedTankSpace,
  unitPriceMismatch,
  totalMismatch,

  /// The car owner rejected a manual verification.
  manualReviewRejected,
}

/// The weight orders statuses for the forward-only rule (data-model §5.3).
enum PaymentStatus {
  pending(0),
  processing(1),
  completed(2),
  failed(2),
  canceled(2);

  const PaymentStatus(this.weight);

  final int weight;

  bool get isTerminal => weight >= 2;
}

enum PaymentFailureReason { insufficientBalance, transferError, unknown }

/// `expired`: a batch filled up, or the car changed owner (API.md §7).
enum InvitationStatus { sent, accepted, rejected, expired }

enum InvitationDirection { sent, received }

enum TopUpStatus { initiating, pending, completed, failed }

enum GaugePosition {
  empty(0),
  quarter(1),
  half(2),
  threeQuarters(3),
  full(4);

  const GaugePosition(this.quarters);

  /// Number of quarters of a full tank, 0–4.
  final int quarters;

  int levelMl(int capacityMl) => (capacityMl * quarters / 4).round();
}

/// The values a camera step reads. [fuelGauge] is read on step 1 only, and
/// only with `AppConstants.kFuelGaugeReading` (FR-048, R48).
enum ScanField { odometer, dte, fuelGauge, liters, unitPrice, total }

enum ScanFieldState { notFound, reading, locked }

/// A value a detection label on the locked photo can name (PU-032).
/// [fuelGauge] marks the needle (R48); [ciroCode] is not a lock field.
enum MarkedValue {
  odometer,
  dte,
  fuelGauge,
  liters,
  unitPrice,
  total,
  ciroCode,
}

enum PumpWarning {
  stationFuelUnsupported,
  litersOverTank,
  priceMismatch,
  totalMismatch,

  /// Dashboard-after step: the odometer went down since the first reading
  /// (FR-046). Shown with the same warning UI.
  odometerDrop,

  /// Either dashboard step: the odometer is below the car's registered total
  /// kilometers, so it was probably misread (FR-049).
  odometerBelowRegistered,
}

enum CaptureStep { dashboardBefore, pump, dashboardAfter }

enum TagAvailability { enabled, disabled, unsupported }
