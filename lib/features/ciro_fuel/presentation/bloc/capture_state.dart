import 'package:equatable/equatable.dart';

import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/readings.dart';

/// Whether the locked reading is being sent (contracts/smart-camera.md §5).
sealed class SubmitState extends Equatable {
  const SubmitState();

  @override
  List<Object?> get props => const [];
}

final class SubmitIdle extends SubmitState {
  const SubmitIdle();
}

final class SubmitSending extends SubmitState {
  const SubmitSending();
}

final class SubmitFailed extends SubmitState {
  const SubmitFailed(this.code);

  final FuelErrorCode code;

  @override
  List<Object?> get props => [code];
}

/// Whether a step locked on a suspected photo needs the owner's review
/// (FR-091).
enum ReviewMark {
  /// No review: a clean photo, or the driver's own car.
  none,

  /// The session is marked when Continue is pressed, before the step is
  /// sent.
  pending,

  /// The session is marked.
  marked,
}

/// State of a capture step: the camera, the field chips, the locked reading.
sealed class CaptureState extends Equatable {
  const CaptureState();

  @override
  List<Object?> get props => const [];
}

final class CaptureInitializing extends CaptureState {
  const CaptureInitializing();
}

final class CaptureScanning extends CaptureState {
  const CaptureScanning({
    this.fields = const {},
    this.torchOn = false,
    this.zoomed = false,
    this.suspectedAttempt = 0,
    this.textTooSmall = false,
  });

  final Map<ScanField, ScanFieldState> fields;
  final bool torchOn;

  /// The text in the box is too small to read well: the hint says to move
  /// closer (R51).
  final bool textTooSmall;

  /// The 2× zoom is on (PU-024, R37).
  final bool zoomed;

  /// 1–3: that many suspected photos were thrown away on this step and the
  /// camera reads again, with the message over it (FR-090). 0: none.
  final int suspectedAttempt;

  @override
  List<Object?> get props => [
    fields,
    torchOn,
    zoomed,
    suspectedAttempt,
    textTooSmall,
  ];
}

final class CaptureLocked<R> extends CaptureState {
  const CaptureLocked({
    required this.reading,
    required this.evidence,
    this.warnings = const {},
    this.gauge,
    this.submit = const SubmitIdle(),
    this.carFuelType,
    this.stepSent = false,
    this.priceChecked = false,
    this.review = ReviewMark.none,
  });

  final R reading;
  final EvidencePhoto evidence;

  /// Pump warnings (FR-042); the dashboard-after step uses `odometerDrop`.
  final Set<PumpWarning> warnings;

  /// Dashboard-after only; `null` until picked.
  final GaugePosition? gauge;
  final SubmitState submit;

  /// Pump step: the car's fuel type, shown read-only.
  final FuelType? carFuelType;

  /// Dashboard-after: the step went through and only `complete` is left, so
  /// the button says **Finish** and calls `complete` only (FR-047).
  final bool stepSent;

  /// Pump step: the published price for the car's fuel was known, so the
  /// review can say whether the pump price matches it (R-8).
  final bool priceChecked;

  /// The photo looked like a photo of a screen and the fueling needs the
  /// owner's review (FR-091, FR-092).
  final ReviewMark review;

  CaptureLocked<R> copyWith({
    Set<PumpWarning>? warnings,
    GaugePosition? gauge,
    SubmitState? submit,
    bool? stepSent,
    ReviewMark? review,
  }) => CaptureLocked<R>(
    reading: reading,
    evidence: evidence,
    warnings: warnings ?? this.warnings,
    gauge: gauge ?? this.gauge,
    submit: submit ?? this.submit,
    carFuelType: carFuelType,
    stepSent: stepSent ?? this.stepSent,
    priceChecked: priceChecked,
    review: review ?? this.review,
  );

  @override
  List<Object?> get props => [
    reading,
    evidence,
    warnings,
    gauge,
    submit,
    carFuelType,
    stepSent,
    priceChecked,
    review,
  ];
}

final class CaptureReadFailed extends CaptureState {
  const CaptureReadFailed({required this.attempts, required this.canAskOwner});

  final int attempts;
  final bool canAskOwner;

  @override
  List<Object?> get props => [attempts, canAskOwner];
}

final class CapturePermissionDenied extends CaptureState {
  const CapturePermissionDenied({this.permanently = false});

  final bool permanently;

  @override
  List<Object?> get props => [permanently];
}

final class CaptureError extends CaptureState {
  const CaptureError(this.code);

  final FuelErrorCode code;

  @override
  List<Object?> get props => [code];
}
