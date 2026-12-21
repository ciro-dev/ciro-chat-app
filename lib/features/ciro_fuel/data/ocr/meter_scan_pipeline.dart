import 'dart:async';
import 'dart:io';
import 'dart:ui' show Size;

import 'package:camera/camera.dart' show CameraImage;
import 'package:flutter/foundation.dart';

import '../../../../core/services/scan_camera.dart';
import '../../../../core/theme/app_constants.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/value_mark.dart';
import '../../domain/services/guide_box.dart';
import 'frame_cropper.dart';
import 'frame_gate.dart';
import 'guide_box_mapper.dart';
import 'input_image_factory.dart';
import 'ocr_engine.dart';
import 'ocr_snapshot.dart';
import 'photo_check.dart';
import 'pixel_source.dart';
import 'raw_frame.dart';
import 'reading_stabilizer.dart';
import 'text_size.dart';
import 'value_mark_mapper.dart';

/// Three recognizer errors in a row end the scan (smart-camera §3 step 8).
class OcrUnavailable implements Exception {
  const OcrUnavailable([this.cause]);

  final Object? cause;

  @override
  String toString() => 'OcrUnavailable($cause)';
}

/// The evidence file of a locked frame.
class PipelineEvidence {
  const PipelineEvidence(this.file, this.capturedAt);

  final File file;
  final DateTime capturedAt;
}

/// One update from the pipeline: changed field states, or the lock.
class PipelineUpdate<C> {
  const PipelineUpdate({
    required this.fields,
    this.locked,
    this.ocrRaw,
    this.evidence,
    this.snapshot,
    this.marks = const [],
    this.photoCheck = PhotoCheckResult.none,
    this.textTooSmall = false,
  });

  final Map<ScanField, ScanFieldState> fields;
  final C? locked;

  /// Even the tallest number in the box is too small to read well: the
  /// driver should move closer (R51).
  final bool textTooSmall;

  /// With [locked]: the photo check of the locked frame (R47).
  final PhotoCheckResult photoCheck;

  /// The locked frame looks like a photo of a screen (FR-090).
  bool get photoSuspected => photoCheck.suspected;

  /// With [locked]: where each value was read on the evidence photo (R39).
  final List<ValueMark> marks;

  /// The locked frame's recognised text, at most 4,000 characters.
  final String? ocrRaw;
  final PipelineEvidence? evidence;

  /// The locked frame's recognised lines (the lab page exports them).
  final OcrSnapshot? snapshot;
}

/// Per-frame numbers for the lab page (T107).
class FrameStats {
  const FrameStats({
    required this.processed,
    required this.dropped,
    required this.uiMicros,
    required this.ocrMillis,
  });

  final int processed;
  final int dropped;

  /// UI-isolate work for the last accepted frame: gate, crop, ring copy.
  final int uiMicros;

  /// Recognizer latency for the last accepted frame.
  final int ocrMillis;
}

typedef EvidenceWriter =
    Future<File> Function(
      RawFrame frame,
      int rotationDegrees,
      String sessionId,
      String step,
    );

/// Checks a locked frame for a photo of a screen; [crop] is the guide box in
/// the frame's buffer pixels (R47).
typedef PhotoCheckRunner =
    Future<PhotoCheckResult> Function(RawFrame full, IntRect crop);

/// Adds what the text alone can't give to a frame's candidate, from the
/// crop's pixels in the text's coordinates: the fuel gauge (R48).
typedef CandidateEnricher<C> =
    C Function(C candidate, OcrSnapshot snapshot, PixelSource pixels);

/// The photo check the readers use: [PhotoCheck.run] unless switched off.
PhotoCheckRunner? get defaultPhotoCheck =>
    AppConstants.kFuelPhotoCheck ? PhotoCheck.run : null;

/// camera frames → gate → crop (+ full-frame copy) → recognizer → box filter →
/// parser → stabilizer → [PipelineUpdate] (contracts/smart-camera.md §3).
class MeterScanPipeline<C> {
  MeterScanPipeline({
    required FrameSource source,
    required OcrEngine Function() engineFactory,
    required C? Function(OcrSnapshot) parse,
    required ReadingStabilizer<C> stabilizer,
    required EvidenceWriter writeEvidence,
    Map<MarkedValue, IntRect> Function(C locked)? boxesOf,
    CandidateEnricher<C>? enrich,
    PhotoCheckRunner? photoCheck,
    FrameGate? gate,
    bool preRotateCrops = false,
    this.maxConsecutiveErrors = 3,
    DateTime Function()? clock,
  }) : _source = source,
       _engineFactory = engineFactory,
       _parse = parse,
       _stabilizer = stabilizer,
       _writeEvidence = writeEvidence,
       _boxesOf = boxesOf,
       _enrich = enrich,
       _photoCheck = photoCheck,
       _gate = gate ?? FrameGate(),
       _preRotate = preRotateCrops,
       _now = clock ?? DateTime.now;

  final FrameSource _source;
  final OcrEngine Function() _engineFactory;
  final C? Function(OcrSnapshot) _parse;
  final ReadingStabilizer<C> _stabilizer;
  final EvidenceWriter _writeEvidence;

  /// The locked candidate's boxes, in the upright crop's pixels.
  final Map<MarkedValue, IntRect> Function(C locked)? _boxesOf;

  /// Runs on each frame the parser found a candidate in; `null`: none.
  final CandidateEnricher<C>? _enrich;

  /// `null`: no photo check (switched off, or a reader that has none).
  final PhotoCheckRunner? _photoCheck;
  final FrameGate _gate;
  final bool _preRotate;
  final int maxConsecutiveErrors;
  final DateTime Function() _now;

  final _stats = StreamController<FrameStats>.broadcast();
  final _sizeHint = TextSizeHint();

  /// The last text logged in a debug build, so each new one prints once.
  String? _lastOcrLog;

  StreamController<PipelineUpdate<C>>? _out;
  StreamSubscription<CameraImage>? _sub;
  OcrEngine? _engine;
  bool _finished = true;
  int _consecutiveErrors = 0;
  int _processed = 0;
  int _dropped = 0;

  /// Frame statistics, for the lab page.
  Stream<FrameStats> get stats => _stats.stream;

  /// Starts one scan. The stream ends after the lock (or with an error).
  ///
  /// [box] is in the portrait preview's fractions. [turnDegrees] is the
  /// further clockwise turn that makes the text upright once the picture is
  /// portrait: 270 when the phone is held on its side with its top to the
  /// left (R53). The recognizer, the gauge reader, the evidence photo and
  /// its marks all see the picture turned that way.
  Stream<PipelineUpdate<C>> start({
    required GuideBox box,
    required Size previewSize,
    required String sessionId,
    required String step,
    int turnDegrees = 0,
  }) {
    _teardownSync();
    _finished = false;
    _consecutiveErrors = 0;
    _processed = 0;
    _dropped = 0;
    _stabilizer.reset();
    _gate.reset();
    _sizeHint.reset();
    _lastOcrLog = null;
    _engine = _engineFactory();
    final out = StreamController<PipelineUpdate<C>>(onCancel: stop);
    _out = out;
    _sub = _source.frames().listen(
      (image) =>
          _onFrame(image, box, previewSize, turnDegrees, sessionId, step),
      onError: (Object e, StackTrace st) => _fail(e, st),
    );
    return out.stream;
  }

  int _rotationFor(RawFrame raw) =>
      // A landscape buffer under a portrait UI must be turned by the sensor
      // orientation (R7); a portrait buffer is already upright.
      raw.width > raw.height ? _source.sensorOrientation : 0;

  void _onFrame(
    CameraImage image,
    GuideBox box,
    Size previewSize,
    int turnDegrees,
    String sessionId,
    String step,
  ) {
    if (_finished) return;
    if (!_gate.tryAcquire()) {
      _dropped++;
      return;
    }
    final sw = Stopwatch()..start();
    final RawFrame full;
    RawFrame crop;
    final int rotation;
    final IntRect rect;
    try {
      final raw = RawFrame.fromCameraImage(image);
      // The box maps through the turn the preview shows; the text needs the
      // driver's turn on top of it.
      final portrait = _rotationFor(raw);
      rotation = (portrait + turnDegrees) % 360;
      rect = GuideBoxMapper.toBuffer(
        guide: box.toRect(previewSize),
        previewSize: previewSize,
        bufferSize: Size(raw.width.toDouble(), raw.height.toDouble()),
        rotationDegrees: portrait,
      );
      crop = FrameCropper.crop(raw, rect);
      // The plugin reuses its buffers after this callback returns, so the
      // frame the evidence photo comes from is copied now.
      full = FrameCropper.copy(raw);
      if (_preRotate && crop.format == FrameFormat.bgra8888) {
        crop = FrameCropper.rotateBgra(crop, rotation);
      }
    } catch (e, st) {
      _gate.release();
      debugPrint('[MeterScanPipeline] frame skipped: $e');
      _countError(e, st);
      return;
    }
    final uiMicros = sw.elapsedMicroseconds;
    unawaited(_process(crop, full, rect, rotation, uiMicros, sessionId, step));
  }

  Future<void> _process(
    RawFrame crop,
    RawFrame full,
    IntRect cropRect,
    int rotation,
    int uiMicros,
    String sessionId,
    String step,
  ) async {
    final engine = _engine;
    if (engine == null || _finished) {
      _gate.release();
      return;
    }
    final ocrWatch = Stopwatch()..start();
    OcrSnapshot snapshot;
    try {
      snapshot = await engine.recognize(
        InputImageFactory.fromCrop(
          crop,
          rotationDegrees: _preRotate ? 0 : rotation,
        ),
      );
      _consecutiveErrors = 0;
    } catch (e, st) {
      _gate.release();
      debugPrint('[MeterScanPipeline] recognizer error: $e');
      _countError(e, st);
      return;
    }
    if (_finished) {
      _gate.release();
      return;
    }
    // Boxes are in the upright crop's own pixels (ML Kit applies rotation).
    final turned = !_preRotate && (rotation == 90 || rotation == 270);
    final w = turned ? crop.height : crop.width;
    final h = turned ? crop.width : crop.height;
    final inside = snapshot.within(IntRect(0, 0, w, h));
    final wasSmall = _sizeHint.on;
    final small = _sizeHint.add(inside);

    var candidate = _parse(inside);
    final enrich = _enrich;
    if (candidate != null && enrich != null) {
      try {
        // The crop's pixels, seen the way the recognizer saw them.
        candidate = enrich(
          candidate,
          inside,
          UprightCrop(crop, _preRotate ? 0 : rotation),
        );
      } catch (e) {
        debugPrint('[MeterScanPipeline] enrich failed: $e');
      }
    }
    if (kDebugMode) _logOcr(inside, candidate);
    final step0 = _stabilizer.add(candidate);
    _processed++;
    _stats.add(
      FrameStats(
        processed: _processed,
        dropped: _dropped,
        uiMicros: uiMicros,
        ocrMillis: ocrWatch.elapsedMilliseconds,
      ),
    );

    final locked = step0.locked;
    if (locked != null) {
      await _onLock(
        step0,
        locked,
        inside,
        full,
        cropRect,
        rotation,
        sessionId,
        step,
      );
    } else if (step0.changed || small != wasSmall) {
      _out?.add(PipelineUpdate<C>(fields: step0.fields, textTooSmall: small));
    }
    _gate.release();
  }

  /// Debug builds print each new text the recognizer returns, with where
  /// each line sits and how tall it is, and what the parser made of it, so a
  /// field test shows why a value was or wasn't read (2026-12-19).
  void _logOcr(OcrSnapshot inside, C? candidate) {
    final lines = [
      for (final l in inside.lines)
        '"${l.text}" @${l.box.left},${l.box.top} h${l.box.height}',
    ];
    final text = lines.isEmpty ? '(no text)' : lines.join(' | ');
    final small = TextSize.tooSmall(inside) == true ? ' · text too small' : '';
    var msg = 'ocr $text → ${candidate ?? 'no reading'}$small';
    if (msg == _lastOcrLog) return;
    _lastOcrLog = msg;
    if (msg.length > 1500) msg = '${msg.substring(0, 1500)}…';
    debugPrint('[MeterScanPipeline] $msg');
  }

  Future<void> _onLock(
    StabilizerStep<C> step,
    C locked,
    OcrSnapshot snapshot,
    RawFrame full,
    IntRect cropRect,
    int rotation,
    String sessionId,
    String stepName,
  ) async {
    final out = _out;
    if (out == null) return;
    if (kDebugMode) debugPrint('[MeterScanPipeline] locked: $locked');
    // 1. Stop the camera stream. Later frames are dropped by `_finished`.
    _finished = true;
    await _sub?.cancel();
    _sub = null;
    // 2. The photo check, on the raw frame: the JPEG loses the fine pattern
    //    it looks for (R47). A failed check is no evidence.
    var check = PhotoCheckResult.none;
    final runCheck = _photoCheck;
    if (runCheck != null) {
      try {
        check = await runCheck(full, cropRect);
      } catch (e) {
        debugPrint('[MeterScanPipeline] photo check failed: $e');
      }
      if (check.suspected) debugPrint('[MeterScanPipeline] $check');
    }
    // 3. The evidence photo is the frame that completed the lock: the third
    //    equal frame. The gate keeps one frame in flight, so no newer frame
    //    can overtake it.
    try {
      final file = await _writeEvidence(full, rotation, sessionId, stepName);
      final text = snapshot.text;
      final ocrRaw = text.length > 4000 ? text.substring(0, 4000) : text;
      out.add(
        PipelineUpdate<C>(
          fields: step.fields,
          locked: locked,
          ocrRaw: ocrRaw,
          evidence: PipelineEvidence(file, _now()),
          snapshot: snapshot,
          marks: _marksOf(locked, full, cropRect, rotation),
          photoCheck: check,
        ),
      );
    } catch (e, st) {
      out.addError(e, st);
    }
    await _closeOut();
  }

  /// The locked values' boxes as marks on the evidence photo: the whole
  /// [full] frame turned upright by [rotation] (R39).
  List<ValueMark> _marksOf(
    C locked,
    RawFrame full,
    IntRect crop,
    int rotation,
  ) {
    final boxes = _boxesOf?.call(locked);
    if (boxes == null) return const [];
    return [
      for (final e in boxes.entries)
        ?ValueMarkMapper.toPhoto(
          e.key,
          e.value,
          crop: crop,
          bufferWidth: full.width,
          bufferHeight: full.height,
          rotationDegrees: rotation,
        ),
    ];
  }

  void _countError(Object e, StackTrace st) {
    _consecutiveErrors++;
    if (_consecutiveErrors >= maxConsecutiveErrors) {
      _fail(OcrUnavailable(e), st);
    }
  }

  void _fail(Object e, StackTrace st) {
    if (_finished) return;
    _finished = true;
    _out?.addError(e, st);
    unawaited(_closeOut());
  }

  Future<void> _closeOut() async {
    final out = _out;
    _out = null;
    await _closeEngine();
    if (out != null && !out.isClosed) await out.close();
  }

  Future<void> _closeEngine() async {
    final engine = _engine;
    _engine = null;
    try {
      await engine?.close();
    } catch (e) {
      debugPrint('[MeterScanPipeline] engine close: $e');
    }
  }

  void _teardownSync() {
    _finished = true;
    unawaited(_sub?.cancel());
    _sub = null;
  }

  /// Cancels everything, closes the engine, deletes no files.
  Future<void> stop() async {
    _finished = true;
    final sub = _sub;
    _sub = null;
    await sub?.cancel();
    final out = _out;
    _out = null;
    await _closeEngine();
    if (out != null && !out.isClosed) {
      unawaited(out.close());
    }
    _gate.reset();
  }

  Future<void> dispose() async {
    await stop();
    await _stats.close();
  }

  @visibleForTesting
  int get consecutiveErrors => _consecutiveErrors;
}
