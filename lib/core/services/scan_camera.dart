import 'dart:async';
import 'dart:io';
import 'dart:ui' show Offset, Size;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show DeviceOrientation;
import 'package:injectable/injectable.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

/// Result of asking for the camera permission.
enum CameraPermissionResult { granted, denied, permanentlyDenied }

/// Thrown by [ScanCamera.open] when the camera permission is missing.
class CameraAccessDenied implements Exception {
  const CameraAccessDenied({this.permanently = false});

  /// True when only the system Settings can grant it now.
  final bool permanently;

  @override
  String toString() => 'CameraAccessDenied(permanently: $permanently)';
}

/// Thrown when the device has no back camera or the camera failed to start.
class ScanCameraUnavailable implements Exception {
  const ScanCameraUnavailable([this.message]);

  final String? message;

  @override
  String toString() => 'ScanCameraUnavailable($message)';
}

/// The part of [ScanCamera] the scan pipeline needs, so tests can feed frames.
abstract interface class FrameSource {
  Stream<CameraImage> frames();

  Future<void> stopFrames();

  int get sensorOrientation;
}

/// Owner of the single [CameraController] used by the Ciro Fuel capture steps
/// (contracts/smart-camera.md §2). It hands out raw frames; it knows nothing
/// about OCR.
@lazySingleton
class ScanCamera implements FrameSource {
  CameraController? _controller;
  final ValueNotifier<CameraController?> _live = ValueNotifier(null);
  Future<void>? _opening;
  StreamController<CameraImage>? _frames;
  bool _firstFrameLogged = false;

  /// The zoom range of [_zoomRangeOf], read once per controller.
  CameraController? _zoomRangeOf;
  double _minZoom = 1;
  double _maxZoom = 1;

  /// Test seams. Production code never changes these.
  @visibleForTesting
  bool isAndroid = Platform.isAndroid;
  @visibleForTesting
  Future<ph.PermissionStatus> Function() readPermission = () =>
      ph.Permission.camera.status;
  @visibleForTesting
  Future<ph.PermissionStatus> Function() askPermission = () =>
      ph.Permission.camera.request();

  /// Valid between [open] and [close]; used only for `CameraPreview`.
  CameraController get controller {
    final c = _controller;
    if (c == null) {
      throw StateError('ScanCamera.controller used before open()');
    }
    return c;
  }

  bool get isOpen => _controller?.value.isInitialized ?? false;

  /// The open controller, or null while the camera is closed. The preview
  /// listens to it, so it never builds on a closed camera: the screen keeps
  /// its scanning state while the app is in the background, and on the
  /// 2026-12-19 iPhone test a rebuild then threw "used before open()".
  ValueListenable<CameraController?> get live => _live;

  /// The preview's size on the portrait screen (the sensor reports
  /// landscape sizes); null while the camera is closed.
  Size? get portraitPreviewSize {
    final size = _controller?.value.previewSize;
    return size == null ? null : Size(size.height, size.width);
  }

  /// Orientation of the sensor in degrees (0 before [open]).
  @override
  int get sensorOrientation => _controller?.description.sensorOrientation ?? 0;

  CameraPermissionResult _map(ph.PermissionStatus status) {
    if (status.isGranted || status.isLimited) {
      return CameraPermissionResult.granted;
    }
    if (status.isPermanentlyDenied || status.isRestricted) {
      return CameraPermissionResult.permanentlyDenied;
    }
    return CameraPermissionResult.denied;
  }

  Future<CameraPermissionResult> requestPermission() async =>
      _map(await askPermission());

  /// Back camera, `ResolutionPreset.high`, no audio, NV21 on Android and
  /// BGRA8888 on iOS. A second call while open is a no-op.
  ///
  /// [preset] is `high` for the app; the lab page also tries `veryHigh`.
  Future<void> open({ResolutionPreset preset = ResolutionPreset.high}) {
    if (isOpen) return Future<void>.value();
    return _opening ??= _open(preset).whenComplete(() => _opening = null);
  }

  Future<void> _open(ResolutionPreset preset) async {
    final permission = _map(await readPermission());
    if (permission != CameraPermissionResult.granted) {
      throw CameraAccessDenied(
        permanently: permission == CameraPermissionResult.permanentlyDenied,
      );
    }
    final cameras = await availableCameras();
    final back = cameras
        .where((c) => c.lensDirection == CameraLensDirection.back)
        .toList();
    if (back.isEmpty) {
      throw const ScanCameraUnavailable('no back camera');
    }
    final controller = CameraController(
      back.first,
      preset,
      enableAudio: false,
      imageFormatGroup: isAndroid
          ? ImageFormatGroup.nv21
          : ImageFormatGroup.bgra8888,
    );
    try {
      await controller.initialize();
    } on CameraException catch (e) {
      await controller.dispose();
      if (e.code == 'CameraAccessDenied' ||
          e.code == 'CameraAccessDeniedWithoutPrompt') {
        throw const CameraAccessDenied();
      }
      if (e.code == 'CameraAccessRestricted') {
        throw const CameraAccessDenied(permanently: true);
      }
      throw ScanCameraUnavailable(e.description ?? e.code);
    }
    await _configure(controller);
    _controller = controller;
    _live.value = controller;
    _firstFrameLogged = false;
  }

  /// Sets up a new camera; one that can't do a step still opens.
  ///
  /// 1. The capture orientation is locked to portrait (R53). The screens are
  ///    portrait, and on iOS the frames and the preview otherwise turn with
  ///    the phone: on the dashboard steps the driver holds it on its side,
  ///    and the picture must stay as the phone sees it. Android frames are
  ///    always the sensor's.
  /// 2. Continuous autofocus and exposure, aimed at the middle of the
  ///    picture (R52). The iOS plugin never sets the focus mode itself, and
  ///    the device keeps the last point of interest, so each new camera
  ///    starts here.
  Future<void> _configure(CameraController c) async {
    await _try(
      'capture orientation',
      () => c.lockCaptureOrientation(DeviceOrientation.portraitUp),
    );
    await _try('focus mode', () => c.setFocusMode(FocusMode.auto));
    await _try('exposure mode', () => c.setExposureMode(ExposureMode.auto));
    if (c.value.focusPointSupported) {
      await _try('focus point', () => c.setFocusPoint(null));
    }
    if (c.value.exposurePointSupported) {
      await _try('exposure point', () => c.setExposurePoint(null));
    }
  }

  /// Focuses and meters at [point] of the preview, from (0, 0) at the top
  /// left to (1, 1) at the bottom right, as a tap on the preview asks (R52).
  /// The focus stays continuous around that point. Returns false when the
  /// camera is closed or can't focus on a point.
  Future<bool> focusAt(Offset point) async {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return false;
    final p = Offset(
      point.dx.clamp(0.0, 1.0).toDouble(),
      point.dy.clamp(0.0, 1.0).toDouble(),
    );
    var focused = false;
    if (c.value.focusPointSupported) {
      focused = await _try('focus point', () => c.setFocusPoint(p));
    }
    if (c.value.exposurePointSupported) {
      await _try('exposure point', () => c.setExposurePoint(p));
    }
    return focused;
  }

  /// Runs [call], logging instead of throwing; true when it worked.
  Future<bool> _try(String what, Future<void> Function() call) async {
    try {
      await call();
      return true;
    } catch (e) {
      debugPrint('[ScanCamera] $what: $e');
      return false;
    }
  }

  /// Raw preview frames. **Single subscription.** Cancelling it stops the
  /// image stream.
  @override
  Stream<CameraImage> frames() {
    final c = _controller;
    if (c == null || !c.value.isInitialized) {
      throw StateError('ScanCamera.frames() called before open()');
    }
    if (_frames != null) {
      throw StateError('ScanCamera.frames() allows one subscription');
    }
    late final StreamController<CameraImage> sc;
    sc = StreamController<CameraImage>(
      onListen: () async {
        try {
          await c.startImageStream((image) {
            if (!_firstFrameLogged) {
              _firstFrameLogged = true;
              debugPrint(
                '[ScanCamera] first frame ${image.width}x${image.height} '
                '${image.format.group} planes=${image.planes.length} '
                'bytesPerRow=${image.planes.first.bytesPerRow} '
                'sensorOrientation=${c.description.sensorOrientation}',
              );
            }
            if (!sc.isClosed) sc.add(image);
          });
        } catch (e, st) {
          if (!sc.isClosed) sc.addError(e, st);
        }
      },
      onCancel: () async {
        _frames = null;
        await _stopImageStream(c);
      },
    );
    _frames = sc;
    return sc.stream;
  }

  Future<void> _stopImageStream(CameraController c) async {
    try {
      if (c.value.isInitialized && c.value.isStreamingImages) {
        await c.stopImageStream();
      }
    } on CameraException catch (e) {
      debugPrint('[ScanCamera] stopImageStream: ${e.code}');
    }
  }

  /// Stops frame delivery. Idempotent.
  @override
  Future<void> stopFrames() async {
    final sc = _frames;
    _frames = null;
    final c = _controller;
    if (c != null) await _stopImageStream(c);
    if (sc != null && !sc.isClosed) await sc.close();
  }

  Future<void> setTorch(bool on) async {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    await c.setFlashMode(on ? FlashMode.torch : FlashMode.off);
  }

  /// The largest zoom the open camera allows; 1 when it is closed.
  Future<double> maxZoom() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return 1;
    await _readZoomRange(c);
    return _maxZoom;
  }

  /// Sets the zoom, clamped to the camera's range, and returns the zoom set.
  /// A no-op returning 1 when the camera is closed.
  Future<double> setZoom(double zoom) async {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return 1;
    await _readZoomRange(c);
    final z = zoom.clamp(_minZoom, _maxZoom).toDouble();
    await c.setZoomLevel(z);
    return z;
  }

  Future<void> _readZoomRange(CameraController c) async {
    if (identical(_zoomRangeOf, c)) return;
    final min = await c.getMinZoomLevel();
    final max = await c.getMaxZoomLevel();
    _minZoom = min;
    _maxZoom = max < min ? min : max;
    _zoomRangeOf = c;
  }

  /// Stops frames and disposes the controller. Idempotent.
  Future<void> close() async {
    try {
      await _opening;
    } catch (_) {
      // The failed open already cleaned up after itself.
    }
    await stopFrames();
    final c = _controller;
    _controller = null;
    _live.value = null;
    _zoomRangeOf = null;
    if (c != null) {
      try {
        await c.dispose();
      } on CameraException catch (e) {
        debugPrint('[ScanCamera] dispose: ${e.code}');
      }
    }
  }
}
