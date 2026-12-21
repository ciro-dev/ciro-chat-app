import 'package:equatable/equatable.dart';

import '../rules/car_qr_payload.dart';
import 'value_mark.dart';

/// How full the fuel gauge read, in eighths of a tank, rounded down when it
/// was read (FR-048, R48).
class GaugeLevel extends Equatable {
  const GaugeLevel(this.eighths) : assert(eighths >= 0 && eighths <= 8);

  /// 0 (empty) to 8 (full).
  final int eighths;

  /// The liters this level means for [capacityMl] (FR-045): never above the
  /// capacity.
  int levelMl(int capacityMl) {
    final ml = (capacityMl * eighths / 8).round();
    return ml > capacityMl ? capacityMl : ml;
  }

  @override
  List<Object?> get props => [eighths];

  @override
  String toString() => 'GaugeLevel($eighths/8)';
}

/// What the driver's camera read from the dashboard (data-model §3.4).
class DashboardReading extends Equatable {
  const DashboardReading({
    required this.odometerKm,
    this.dteKm,
    this.gauge,
    this.qrValue,
    this.qrRead = false,
    this.ciroCodeMatches,
    this.ocrRaw = '',
    this.marks = const [],
    this.photoSuspected = false,
  });

  final int odometerKm;
  final int? dteKm;

  /// The fuel gauge, when the camera read it (dashboard-before only,
  /// FR-048). Then it is the tank level before fueling and the driver isn't
  /// asked to pick one.
  final GaugeLevel? gauge;

  /// The car QR code found in the same frame (dashboard-before only). Never
  /// stored: it is the car's tag id (G-38).
  final String? qrValue;

  /// A Ciro code was found, for a reading restored from this phone's cache,
  /// where [qrValue] is gone (R40).
  final bool qrRead;

  /// Whether that code belongs to the car the session started with: `null`
  /// when unknown (PU-032, R38).
  final bool? ciroCodeMatches;

  /// The recognised text of the locked frame, at most 4,000 characters.
  final String ocrRaw;

  /// Where each value was read on the evidence photo; for the review only.
  final List<ValueMark> marks;

  /// The photo check found signs of a photo of a screen (FR-090). The
  /// capture step throws such a lock away, or accepts it on the 4th try or
  /// in a session already marked for the owner's review (FR-091).
  final bool photoSuspected;

  /// A Ciro code was read on this step's photo (PU-021).
  bool get ciroCodeRead =>
      qrRead || ciroCodeMatches != null || parseCarQrPayload(qrValue) != null;

  DashboardReading copyWith({
    bool? ciroCodeMatches,
    List<ValueMark>? marks,
    bool? photoSuspected,
  }) => DashboardReading(
    odometerKm: odometerKm,
    dteKm: dteKm,
    gauge: gauge,
    qrValue: qrValue,
    qrRead: qrRead,
    ciroCodeMatches: ciroCodeMatches ?? this.ciroCodeMatches,
    ocrRaw: ocrRaw,
    marks: marks ?? this.marks,
    photoSuspected: photoSuspected ?? this.photoSuspected,
  );

  @override
  List<Object?> get props => [
    odometerKm,
    dteKm,
    gauge,
    qrValue,
    qrRead,
    ciroCodeMatches,
    ocrRaw,
    marks,
    photoSuspected,
  ];

  /// Never prints [qrValue] (G-38).
  @override
  String toString() =>
      'DashboardReading($odometerKm km, dte: $dteKm, gauge: $gauge, '
      'code: $ciroCodeRead, '
      'matches: $ciroCodeMatches, suspected: $photoSuspected)';
}

/// What the camera read from the pump display.
class PumpReading extends Equatable {
  const PumpReading({
    required this.litersMl,
    required this.litersDecimals,
    required this.unitPriceMilli,
    required this.totalHalalas,
    this.ocrRaw = '',
    this.marks = const [],
    this.photoSuspected = false,
  });

  final int litersMl;

  /// 1–3: the decimals shown on the pump (FR-004). `38.45` → 2, `30.000` → 3.
  final int litersDecimals;
  final int unitPriceMilli;
  final int totalHalalas;
  final String ocrRaw;

  /// Where each value was read on the evidence photo; for the review only.
  final List<ValueMark> marks;

  /// As [DashboardReading.photoSuspected] (FR-090).
  final bool photoSuspected;

  PumpReading copyWith({bool? photoSuspected}) => PumpReading(
    litersMl: litersMl,
    litersDecimals: litersDecimals,
    unitPriceMilli: unitPriceMilli,
    totalHalalas: totalHalalas,
    ocrRaw: ocrRaw,
    marks: marks,
    photoSuspected: photoSuspected ?? this.photoSuspected,
  );

  @override
  List<Object?> get props => [
    litersMl,
    litersDecimals,
    unitPriceMilli,
    totalHalalas,
    ocrRaw,
    marks,
    photoSuspected,
  ];
}

/// The evidence JPEG, local until the step is accepted.
class EvidencePhoto extends Equatable {
  const EvidencePhoto({
    required this.filePath,
    required this.ocrRaw,
    required this.capturedAt,
  });

  final String filePath;

  /// At most 4,000 characters.
  final String ocrRaw;
  final DateTime capturedAt;

  @override
  List<Object?> get props => [filePath, ocrRaw, capturedAt];
}

/// The readings the server holds for a session.
class SessionReadings extends Equatable {
  const SessionReadings({
    this.before,
    this.after,
    this.beforeSkipped = false,
    this.afterSkipped = false,
    this.pumpEnteredByOwner = false,
    this.skippedBeforeAt,
    this.skippedAfterAt,
    this.pumpEnteredAt,
  });

  static const SessionReadings empty = SessionReadings();

  final DashboardReading? before;
  final DashboardReading? after;
  final bool beforeSkipped;
  final bool afterSkipped;
  final bool pumpEnteredByOwner;
  final DateTime? skippedBeforeAt;
  final DateTime? skippedAfterAt;
  final DateTime? pumpEnteredAt;

  @override
  List<Object?> get props => [
    before,
    after,
    beforeSkipped,
    afterSkipped,
    pumpEnteredByOwner,
    skippedBeforeAt,
    skippedAfterAt,
    pumpEnteredAt,
  ];
}
