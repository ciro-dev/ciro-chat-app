import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'package:camera/camera.dart' show ResolutionPreset;
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/services/scan_camera.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/readings.dart';
import '../../domain/entities/scan_progress.dart';
import 'capture_state.dart';
import 'reading_lock_feedback.dart';

/// Shared life cycle of a capture step (contracts/smart-camera.md §5): the
/// camera, the 10 s read timer, attempts, Rescan, torch and clean-up. There is
/// **no action that sets a value**: the reading only comes from the reader.
abstract class CaptureCubitBase<R> extends Cubit<CaptureState> {
  CaptureCubitBase(this.camera, this.feedback)
    : super(const CaptureInitializing());

  final ScanCamera camera;
  final ReadingLockFeedback feedback;

  /// 10 s from each scan start with no lock → read failed.
  @visibleForTesting
  Duration readTimeout = const Duration(seconds: 10);

  /// Turns on once B-23 ships (T233); until then "ask the owner" stays off.
  bool ownerRequestsEnabled = false;

  /// Called when the session changed under this step (a 409, 410 or 404, or a
  /// step that went through). The session host reloads the session.
  VoidCallback? onSessionChanged;

  /// Attempts that ended without a lock. Lives here, so it resets with the
  /// step (FR-026).
  int attempts = 0;

  /// Suspected photos thrown away on this step, apart from [attempts]. In
  /// memory only, so it restarts with the step (FR-091, R47).
  int suspectedLocks = 0;

  /// Suspected photos thrown away before the next one is accepted.
  static const maxSuspectedTries = 3;

  /// The message over the camera after a suspected photo, until a lock is
  /// accepted.
  bool _showSuspected = false;

  /// The reader's last move-closer hint on this scan (R51).
  bool _textTooSmall = false;

  StreamSubscription<ScanProgress<R>>? _sub;
  Timer? _timer;
  Size? _previewSize;
  bool _torchOn = false;

  /// The driver's zoom choice; kept across rescans on this step (R37).
  bool _zoomed = false;
  bool _resumeScan = false;
  bool _resumeCameraOnly = false;
  EvidencePhoto? _evidence;
  bool _evidenceHandedOff = false;

  /// Starts the reader for this step.
  Stream<ScanProgress<R>> startReader(Size previewSize);

  Future<void> stopReader();

  /// The state shown once the reader locked. Subclasses add warnings here.
  CaptureLocked<R> buildLocked(R reading, EvidencePhoto evidence) =>
      CaptureLocked<R>(reading: reading, evidence: evidence);

  /// Whether [reading] locked on a suspected photo (FR-090).
  @protected
  bool photoSuspectedOf(R reading) => false;

  /// The session is already marked for the owner's review: a suspected
  /// photo is accepted at once (FR-091).
  @protected
  bool get sessionMarkedForReview => false;

  /// The driver owns the car: the 4th suspected photo is accepted with no
  /// review, because the money is theirs (FR-091).
  @protected
  bool get drivingOwnCar => false;

  /// Marks the session for the owner's review, before a step with a
  /// suspected photo is sent (FR-091).
  @protected
  Future<Either<FuelFailure, Object?>> markForReview() async => right(null);

  CaptureScanning _scanning([
    Map<ScanField, ScanFieldState> fields = const {},
  ]) => CaptureScanning(
    fields: fields,
    torchOn: _torchOn,
    zoomed: _zoomed,
    suspectedAttempt: _showSuspected ? suspectedLocks : 0,
    textTooSmall: _textTooSmall,
  );

  /// The camera resolution for this step; the dashboard steps may ask for
  /// 1080p (R54).
  ResolutionPreset get cameraPreset => ResolutionPreset.high;

  /// Opens the camera and starts the first scan.
  Future<void> start(Size previewSize) async {
    _previewSize = previewSize;
    emit(const CaptureInitializing());
    await _beginScan();
  }

  Future<void> _beginScan() async {
    final size = _previewSize;
    if (size == null || isClosed) return;
    final permission = await camera.requestPermission();
    if (isClosed) return;
    if (permission != CameraPermissionResult.granted) {
      emit(
        CapturePermissionDenied(
          permanently: permission == CameraPermissionResult.permanentlyDenied,
        ),
      );
      return;
    }
    try {
      await camera.open(preset: cameraPreset);
    } on CameraAccessDenied catch (e) {
      if (!isClosed) emit(CapturePermissionDenied(permanently: e.permanently));
      return;
    } catch (e) {
      debugPrint('[Capture] camera failed: $e');
      if (!isClosed) emit(const CaptureError(FuelErrorCode.cameraUnavailable));
      return;
    }
    if (isClosed) return;
    if (_zoomed) {
      // A new camera starts at 1×: put the driver's zoom back.
      try {
        await camera.setZoom(await _zoomTarget());
      } catch (e) {
        debugPrint('[Capture] zoom after open: $e');
        _zoomed = false;
      }
      if (isClosed) return;
    }
    _textTooSmall = false;
    emit(_scanning());
    _timer?.cancel();
    _timer = Timer(readTimeout, _onTimeout);
    var lockedOnce = false;
    await _sub?.cancel();
    _sub = startReader(size).listen(
      (p) async {
        if (isClosed) return;
        final locked = p.locked;
        if (locked == null) {
          _textTooSmall = p.textTooSmall;
          emit(_scanning(p.fields));
          return;
        }
        if (lockedOnce) return;
        lockedOnce = true;
        _timer?.cancel();
        final evidence = p.evidence!;
        final suspected = photoSuspectedOf(locked);
        if (suspected &&
            !sessionMarkedForReview &&
            suspectedLocks < maxSuspectedTries) {
          // FR-090: thrown away, and the camera reads again at once with the
          // message over it. The camera stays open.
          suspectedLocks++;
          _showSuspected = true;
          emit(_scanning());
          unawaited(_deleteFile(evidence.filePath));
          await _beginScan();
          return;
        }
        _showSuspected = false;
        _evidence = evidence;
        final review = !suspected
            ? ReviewMark.none
            : sessionMarkedForReview
            ? ReviewMark.marked
            : drivingOwnCar
            ? ReviewMark.none
            : ReviewMark.pending;
        emit(buildLocked(locked, evidence).copyWith(review: review));
        unawaited(feedback.lock());
        // The camera is not needed while the driver checks the values.
        _torchOn = false;
        try {
          await camera.close();
        } catch (e) {
          debugPrint('[Capture] camera close after lock: $e');
        }
      },
      onError: (Object e) {
        debugPrint('[Capture] reader error: $e');
        _timer?.cancel();
        if (!isClosed) emit(const CaptureError(FuelErrorCode.ocrUnavailable));
      },
    );
  }

  Future<void> _onTimeout() async {
    if (isClosed || state is! CaptureScanning) return;
    attempts++;
    await _stopScan();
    if (isClosed) return;
    emit(
      CaptureReadFailed(
        attempts: attempts,
        canAskOwner: attempts >= 3 && ownerRequestsEnabled,
      ),
    );
  }

  Future<void> _stopScan() async {
    _timer?.cancel();
    final sub = _sub;
    _sub = null;
    await sub?.cancel();
    await stopReader();
  }

  /// Drops the locked values (and the photo) and reads again.
  Future<void> rescan() async {
    final s = state;
    if (s is! CaptureLocked<R> && s is! CaptureReadFailed) return;
    await _deleteEvidence();
    emit(const CaptureInitializing());
    await _beginScan();
  }

  /// Tries again after a permission or camera failure.
  Future<void> retry() async {
    final s = state;
    if (s is! CaptureError && s is! CapturePermissionDenied) return;
    emit(const CaptureInitializing());
    await _beginScan();
  }

  Future<void> toggleTorch() async {
    final s = state;
    if (s is! CaptureScanning) return;
    _torchOn = !s.torchOn;
    try {
      await camera.setTorch(_torchOn);
    } catch (e) {
      debugPrint('[Capture] torch: $e');
      _torchOn = s.torchOn;
      return;
    }
    emit(_scanning(s.fields));
  }

  /// 2×, or the camera's maximum when it is lower.
  Future<double> _zoomTarget() async => math.min(2.0, await camera.maxZoom());

  /// Switches between 1× and 2× while scanning (PU-024, R37). A camera that
  /// cannot zoom, or fails to, leaves the state as it was.
  Future<void> toggleZoom() async {
    final s = state;
    if (s is! CaptureScanning) return;
    final want = !s.zoomed;
    try {
      final target = want ? await _zoomTarget() : 1.0;
      if (want && target <= 1.0) return;
      await camera.setZoom(target);
    } catch (e) {
      debugPrint('[Capture] zoom: $e');
      return;
    }
    _zoomed = want;
    if (isClosed) return;
    final now = state;
    if (now is CaptureScanning) emit(_scanning(now.fields));
  }

  /// A tap on the preview while scanning: focus and meter at [point] of the
  /// preview, (0, 0) top left to (1, 1) bottom right (R52, PU-025).
  Future<void> focusAt(Offset point) async {
    if (state is! CaptureScanning) return;
    try {
      await camera.focusAt(point);
    } catch (e) {
      debugPrint('[Capture] focus: $e');
    }
  }

  /// The screen is going to the background: release the camera.
  Future<void> onAppInactive() async {
    final s = state;
    _resumeScan = s is CaptureInitializing || s is CaptureScanning;
    _resumeCameraOnly = s is CaptureReadFailed;
    if (!_resumeScan && !_resumeCameraOnly) return;
    await _stopScan();
    _torchOn = false;
    try {
      await camera.close();
    } catch (e) {
      debugPrint('[Capture] camera close on inactive: $e');
    }
  }

  Future<void> onAppResumed() async {
    if (_resumeScan) {
      _resumeScan = false;
      emit(const CaptureInitializing());
      await _beginScan();
    } else if (_resumeCameraOnly) {
      _resumeCameraOnly = false;
      try {
        await camera.open(preset: cameraPreset);
      } catch (e) {
        if (!isClosed) {
          emit(const CaptureError(FuelErrorCode.cameraUnavailable));
        }
      }
    }
  }

  /// Sends the locked values with [send] (online only, FR-006). Success leaves
  /// the state at "sending" until the session host swaps this step out;
  /// a failure keeps the values and the photo so Continue can be tried again.
  /// Nothing is retried or queued (SC-011).
  ///
  /// A suspected photo that needs the owner's review marks the session
  /// first; if that fails, nothing is sent (FR-091).
  @protected
  Future<void> submitWith(
    Future<Either<FuelFailure, Object?>> Function(CaptureLocked<R> locked) send,
  ) async {
    final s = state;
    if (s is! CaptureLocked<R> || s.submit is SubmitSending) return;
    var sending = s.copyWith(submit: const SubmitSending());
    emit(sending);
    if (s.review == ReviewMark.pending) {
      final marked = await markForReview();
      if (isClosed) return;
      final failure = marked.match<FuelFailure?>((f) => f, (_) => null);
      if (failure != null) {
        _submitFailed(failure);
        return;
      }
      final now = state;
      if (now is CaptureLocked<R>) {
        sending = now.copyWith(review: ReviewMark.marked);
        emit(sending);
      }
    }
    final result = await send(sending);
    if (isClosed) return;
    result.match(_submitFailed, (_) {
      evidenceHandedOff();
      onSessionChanged?.call();
    });
  }

  void _submitFailed(FuelFailure f) {
    final now = state;
    if (now is CaptureLocked<R>) {
      emit(now.copyWith(submit: SubmitFailed(f.code)));
    }
    if (f.code == FuelErrorCode.stepOutOfOrder ||
        f.code == FuelErrorCode.sessionExpired ||
        f.code == FuelErrorCode.notFound) {
      onSessionChanged?.call();
    }
  }

  /// Marks the evidence as handed to the repository, so closing the Cubit
  /// does not delete it (the repository deletes it once the step is accepted).
  @protected
  void evidenceHandedOff() => _evidenceHandedOff = true;

  Future<void> _deleteEvidence() async {
    final e = _evidence;
    _evidence = null;
    if (e == null) return;
    await _deleteFile(e.filePath);
  }

  Future<void> _deleteFile(String path) async {
    try {
      final f = File(path);
      if (f.existsSync()) await f.delete();
    } catch (err) {
      debugPrint('[Capture] delete evidence: $err');
    }
  }

  @override
  Future<void> close() async {
    // The six steps of contracts/smart-camera.md §5, in order.
    try {
      await _sub?.cancel(); // 1
      _sub = null;
    } catch (e) {
      debugPrint('[Capture] close/1: $e');
    }
    try {
      await stopReader(); // 2
    } catch (e) {
      debugPrint('[Capture] close/2: $e');
    }
    if (_zoomed) {
      // The camera is shared: leave it at 1× for the next screen.
      _zoomed = false;
      try {
        await camera.setZoom(1.0);
      } catch (e) {
        debugPrint('[Capture] close/zoom: $e');
      }
    }
    try {
      await camera.close(); // 3
    } catch (e) {
      debugPrint('[Capture] close/3: $e');
    }
    _timer?.cancel(); // 4
    if (!_evidenceHandedOff) await _deleteEvidence(); // 5
    return super.close(); // 6
  }
}
