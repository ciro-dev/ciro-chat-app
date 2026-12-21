import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/services/scan_camera.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/fuel_prices.dart';
import '../../domain/entities/fuel_session.dart';
import '../../domain/entities/readings.dart';
import '../../domain/entities/scan_progress.dart';
import '../../domain/repositories/fuel_session_repository.dart';
import '../../domain/repositories/stations_repository.dart';
import '../../domain/rules/pump_checks.dart';
import '../../domain/services/guide_box.dart';
import '../../domain/services/pump_reader.dart';
import 'capture_cubit_base.dart';
import 'capture_state.dart';
import 'reading_lock_feedback.dart';

/// Reads liters, unit price and total from the pump display. The fuel type is
/// the car's and is shown read-only: the driver never picks it (FR-041).
@injectable
class PumpCaptureCubit extends CaptureCubitBase<PumpReading> {
  PumpCaptureCubit(
    ScanCamera camera,
    this._reader,
    ReadingLockFeedback feedback,
    this._repository,
    this._stations,
    @factoryParam this.sessionId,
    @factoryParam this.carFuelType,
  ) : super(camera, feedback);

  final PumpReader _reader;
  final FuelSessionRepository _repository;
  final StationsRepository _stations;
  final String sessionId;
  final FuelType carFuelType;

  StartedSession? _context;
  FuelPrices? _prices;

  @override
  Future<void> start(Size previewSize) async {
    _context = await _repository.cachedActive();
    try {
      _prices = await _stations.watchPrices().first.timeout(
        const Duration(seconds: 2),
      );
    } catch (e) {
      debugPrint('[PumpCapture] cached prices: $e');
    }
    return super.start(previewSize);
  }

  @override
  Stream<ScanProgress<PumpReading>> startReader(Size previewSize) => _reader
      .start(GuideBox.pump, previewSize: previewSize, sessionId: sessionId);

  @override
  Future<void> stopReader() => _reader.stop();

  @override
  bool photoSuspectedOf(PumpReading reading) => reading.photoSuspected;

  @override
  bool get sessionMarkedForReview => _context?.session.markedForReview ?? false;

  @override
  bool get drivingOwnCar => _context?.drivenByOwner ?? false;

  @override
  Future<Either<FuelFailure, Object?>> markForReview() =>
      _repository.requestOwnerReview(sessionId, CaptureStep.pump);

  /// FR-042: none of these blocks Continue; each says the payment will
  /// probably be rejected. A missing station or price list skips that check.
  @override
  CaptureLocked<PumpReading> buildLocked(
    PumpReading reading,
    EvidencePhoto evidence,
  ) {
    final car = _context?.car;
    final tank =
        car?.tankCapacityMl ?? _context?.session.carTankCapacityMlSnapshot;
    return CaptureLocked<PumpReading>(
      reading: reading,
      evidence: evidence,
      carFuelType: carFuelType,
      priceChecked: tank != null && _prices?.priceMilli[carFuelType] != null,
      warnings: tank == null
          ? const {}
          : PumpChecks.warnings(
              reading,
              carFuel: carFuelType,
              tankCapacityMl: tank,
              station: _context?.station,
              prices: _prices,
            ),
    );
  }

  /// Continue: sends the pump step. The fuel type sent is always the car's.
  Future<void> submit() => submitWith(
    (locked) => _repository.sendPumpReading(
      sessionId,
      locked.reading,
      carFuelType,
      locked.evidence,
    ),
  );
}
