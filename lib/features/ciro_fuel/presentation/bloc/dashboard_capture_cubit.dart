import 'dart:ui' show Size;

import 'package:camera/camera.dart' show ResolutionPreset;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/services/scan_camera.dart';
import '../../../../core/theme/app_constants.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/fuel_session.dart';
import '../../domain/entities/readings.dart';
import '../../domain/entities/scan_progress.dart';
import '../../domain/repositories/fuel_session_repository.dart';
import '../../domain/rules/car_qr_payload.dart';
import '../../domain/rules/odometer_check.dart';
import '../../domain/rules/tank_level.dart';
import '../../domain/services/dashboard_reader.dart';
import '../../domain/services/guide_box.dart';
import 'capture_cubit_base.dart';
import 'capture_state.dart';
import 'reading_lock_feedback.dart';

enum DashboardCaptureMode { before, after }

/// The guide box of a dashboard step: the whole cluster when the phone is
/// held sideways (R53); otherwise taller on step 1 when it reads the fuel
/// gauge (R48). The view draws the same box the reader crops.
GuideBox dashboardGuideBox({required bool readsGauge, bool sideways = false}) =>
    sideways
    ? GuideBox.dashboardSideways
    : readsGauge
    ? GuideBox.dashboardWithGauge
    : GuideBox.dashboard;

/// Reads the dashboard before and after fueling. [DashboardCaptureMode.before]
/// also looks for the car QR code in the locked frame.
@injectable
class DashboardCaptureCubit extends CaptureCubitBase<DashboardReading> {
  DashboardCaptureCubit(
    ScanCamera camera,
    this._reader,
    ReadingLockFeedback feedback,
    this._repository,
    @factoryParam this.mode,
    @factoryParam this.sessionId,
  ) : super(camera, feedback);

  final DashboardReader _reader;
  final FuelSessionRepository _repository;
  StartedSession? _context;
  final DashboardCaptureMode mode;
  final String sessionId;

  String get step => mode == DashboardCaptureMode.before
      ? 'dashboard-before'
      : 'dashboard-after';

  /// [AppConstants.kFuelGaugeReading] unless a test sets it.
  @visibleForTesting
  bool gaugeReadingEnabled = AppConstants.kFuelGaugeReading;

  /// [AppConstants.kFuelSidewaysDashboard] unless a test sets it.
  @visibleForTesting
  bool sidewaysEnabled = AppConstants.kFuelSidewaysDashboard;

  /// [AppConstants.kFuelHdDashboard] unless a test sets it.
  @visibleForTesting
  bool hdEnabled = AppConstants.kFuelHdDashboard;

  /// 1920 × 1080 when [hdEnabled] (R54), otherwise the usual 1280 × 720.
  @override
  ResolutionPreset get cameraPreset =>
      hdEnabled ? ResolutionPreset.veryHigh : ResolutionPreset.high;

  /// Step 1 reads the fuel gauge (FR-048); step 3 never does.
  bool get readsGauge =>
      mode == DashboardCaptureMode.before && gaugeReadingEnabled;

  @override
  Stream<ScanProgress<DashboardReading>> startReader(Size previewSize) =>
      _reader.start(
        dashboardGuideBox(readsGauge: readsGauge, sideways: sidewaysEnabled),
        previewSize: previewSize,
        readQr: mode == DashboardCaptureMode.before,
        readGauge: readsGauge,
        sideways: sidewaysEnabled,
        sessionId: sessionId,
        step: step,
      );

  @override
  Future<void> stopReader() => _reader.stop();

  CaptureStep get _captureStep => mode == DashboardCaptureMode.before
      ? CaptureStep.dashboardBefore
      : CaptureStep.dashboardAfter;

  @override
  bool photoSuspectedOf(DashboardReading reading) => reading.photoSuspected;

  @override
  bool get sessionMarkedForReview => _context?.session.markedForReview ?? false;

  @override
  bool get drivingOwnCar => _context?.drivenByOwner ?? false;

  @override
  Future<Either<FuelFailure, Object?>> markForReview() =>
      _repository.requestOwnerReview(sessionId, _captureStep);

  @override
  Future<void> start(Size previewSize) async {
    // The car, the earlier readings and the tank, from the cache.
    _context = await _repository.cachedActive();
    return super.start(previewSize);
  }

  @override
  CaptureLocked<DashboardReading> buildLocked(
    DashboardReading reading,
    EvidencePhoto evidence,
  ) => CaptureLocked<DashboardReading>(
    // Step 1: does the Ciro code in the photo belong to the car this session
    // started with (PU-032, R38)? Unknown after a restart.
    reading: mode == DashboardCaptureMode.before
        ? reading.copyWith(
            ciroCodeMatches: ciroCodeMatches(
              reading.qrValue,
              _context?.startId,
            ),
          )
        : reading,
    evidence: evidence,
    warnings: {
      if (mode == DashboardCaptureMode.after &&
          OdometerCheck.looksMisread(
            _context?.session.readings.before,
            reading,
          ))
        PumpWarning.odometerDrop,
      if (OdometerCheck.belowRegistered(reading, _context?.car?.lifetimeKm))
        PumpWarning.odometerBelowRegistered,
    },
  );

  /// The car's tank, for turning a gauge position into liters.
  int? get _tankMl =>
      _context?.car?.tankCapacityMl ??
      _context?.session.carTankCapacityMlSnapshot;

  /// The tank level before fueling, from step 1 on this phone.
  int? get _levelBeforeMl => _context?.tankLevelBeforeMl;

  /// The gauge the camera read on step 1, if it did (FR-048).
  GaugeLevel? get _readGauge {
    final s = state;
    if (mode != DashboardCaptureMode.before) return null;
    return s is CaptureLocked<DashboardReading> ? s.reading.gauge : null;
  }

  /// The level before fueling is needed at step 1 (the server checks the
  /// liters against the space left, API.md §9.2). There the camera's
  /// reading gives it, or else the driver picks one (FR-045, FR-048). Step 3
  /// asks only when this phone has no level from step 1.
  bool get needsGauge => mode == DashboardCaptureMode.before
      ? _readGauge == null
      : _levelBeforeMl == null;

  /// The driver picks where the fuel gauge stands. Ignored when the camera
  /// read it: only Rescan changes a read value (FR-024).
  void pickGauge(GaugePosition position) {
    final s = state;
    if (!needsGauge || s is! CaptureLocked<DashboardReading>) return;
    emit(s.copyWith(gauge: position));
  }

  /// Continue. Before: keeps the level (read or picked), then sends the
  /// step. After:
  /// sends the step with the level from step 1 and then `complete` in one
  /// action (FR-047); when only `complete` failed, Finish calls `complete`
  /// and nothing else.
  Future<void> submit() async {
    final s = state;
    if (s is! CaptureLocked<DashboardReading>) return;
    final after = mode == DashboardCaptureMode.after;
    if (needsGauge && s.gauge == null && !s.stepSent) return;
    await submitWith((locked) async {
      if (!locked.stepSent) {
        final tank = _tankMl;
        final read = after ? null : locked.reading.gauge;
        final level = tank == null
            ? _levelBeforeMl
            : read != null
            ? read.levelMl(tank)
            : locked.gauge != null
            ? tankLevelMl(locked.gauge!, tank)
            : _levelBeforeMl;
        if (level == null) {
          return left<FuelFailure, Object?>(
            const FuelFailure(FuelErrorCode.carIncomplete),
          );
        }
        if (!after) {
          await _repository.saveTankLevelBefore(sessionId, level);
          return _repository.sendDashboardBefore(
            sessionId,
            locked.reading,
            locked.evidence,
          );
        }
        final sent = await _repository.sendDashboardAfter(
          sessionId,
          locked.reading,
          level,
          locked.evidence,
        );
        if (sent.isLeft()) return sent;
        final now = state;
        if (now is CaptureLocked<DashboardReading>) {
          emit(now.copyWith(stepSent: true));
        }
      }
      return _repository.complete(sessionId);
    });
  }
}
