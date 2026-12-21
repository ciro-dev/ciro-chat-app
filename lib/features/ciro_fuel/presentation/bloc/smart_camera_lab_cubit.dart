import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' show Size;

import 'package:camera/camera.dart' show ResolutionPreset;
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../core/services/scan_camera.dart';
import '../../data/ocr/dashboard_reader_service.dart' show readGaugeOf;
import '../../data/ocr/dashboard_text_parser.dart';
import '../../data/ocr/evidence_writer.dart';
import '../../data/ocr/meter_scan_pipeline.dart';
import '../../data/ocr/ocr_engine.dart';
import '../../data/ocr/ocr_snapshot.dart';
import '../../data/ocr/photo_check.dart';
import '../../data/ocr/pump_text_parser.dart';
import '../../data/ocr/raw_frame.dart';
import '../../data/ocr/reading_stabilizer.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/services/car_tag_reader.dart';
import '../../domain/services/guide_box.dart';

enum LabMode { dashboard, pump }

/// Percentile of [values] (nearest rank); `0` when empty.
int percentile(List<int> values, double p) {
  if (values.isEmpty) return 0;
  final sorted = [...values]..sort();
  final i = ((sorted.length - 1) * p).ceil();
  return sorted[i.clamp(0, sorted.length - 1)];
}

class LabState extends Equatable {
  const LabState({
    this.mode = LabMode.dashboard,
    this.preset = ResolutionPreset.high,
    this.running = false,
    this.fields = const {},
    this.lockedText,
    this.processed = 0,
    this.dropped = 0,
    this.fps = 0,
    this.ocrMillisP50 = 0,
    this.uiMillisP90 = 0,
    this.exportedTo,
    this.error,
    this.tagId,
    this.readingTag = false,
    this.photoCheckText,
    this.recaptured = false,
  });

  final LabMode mode;
  final ResolutionPreset preset;
  final bool running;
  final Map<ScanField, ScanFieldState> fields;

  /// The values read at the lock, as text for the overlay.
  final String? lockedText;
  final int processed;
  final int dropped;
  final double fps;
  final int ocrMillisP50;
  final double uiMillisP90;
  final String? exportedTo;
  final String? error;

  /// The last NFC tag UID read, so admins can pair tags (quickstart §2.2).
  final String? tagId;
  final bool readingTag;

  /// The photo check of the locked frame, with its numbers (R47).
  final String? photoCheckText;

  /// The label Export writes: this frame is a photo of a screen (T323).
  final bool recaptured;

  LabState copyWith({
    LabMode? mode,
    ResolutionPreset? preset,
    bool? running,
    Map<ScanField, ScanFieldState>? fields,
    String? lockedText,
    bool clearLocked = false,
    int? processed,
    int? dropped,
    double? fps,
    int? ocrMillisP50,
    double? uiMillisP90,
    String? exportedTo,
    String? error,
    String? tagId,
    bool? readingTag,
    String? photoCheckText,
    bool? recaptured,
  }) => LabState(
    mode: mode ?? this.mode,
    preset: preset ?? this.preset,
    running: running ?? this.running,
    fields: fields ?? this.fields,
    lockedText: clearLocked ? null : (lockedText ?? this.lockedText),
    processed: processed ?? this.processed,
    dropped: dropped ?? this.dropped,
    fps: fps ?? this.fps,
    ocrMillisP50: ocrMillisP50 ?? this.ocrMillisP50,
    uiMillisP90: uiMillisP90 ?? this.uiMillisP90,
    exportedTo: exportedTo ?? this.exportedTo,
    error: error,
    tagId: tagId ?? this.tagId,
    readingTag: readingTag ?? this.readingTag,
    photoCheckText: clearLocked
        ? null
        : (photoCheckText ?? this.photoCheckText),
    recaptured: recaptured ?? this.recaptured,
  );

  @override
  List<Object?> get props => [
    mode,
    preset,
    running,
    fields,
    lockedText,
    processed,
    dropped,
    fps,
    ocrMillisP50,
    uiMillisP90,
    exportedTo,
    error,
    tagId,
    readingTag,
    photoCheckText,
    recaptured,
  ];
}

/// Dev-only (`ENABLE_DEV_TOOLS`): runs the scan pipeline with live numbers and
/// exports `{frame.jpg, ocr.json, expected.json}` for the eval set (T107),
/// with `frame_luma.png` and `photo_check.json` for the photo check (T323).
@injectable
class SmartCameraLabCubit extends Cubit<LabState> {
  SmartCameraLabCubit(this.camera, this._engines, this._tags)
    : super(const LabState());

  final ScanCamera camera;
  final OcrEngineFactory _engines;
  final CarTagReader _tags;

  StreamSubscription<PipelineUpdate<Object?>>? _sub;
  StreamSubscription<FrameStats>? _statsSub;
  MeterScanPipeline<Object?>? _pipeline;
  final _ocrMs = <int>[];
  final _uiMicros = <int>[];
  final _stamps = <DateTime>[];
  File? _lockedFrame;
  OcrSnapshot? _lockedSnapshot;
  RawFrame? _lockedRaw;
  IntRect? _lockedCrop;
  PhotoCheckResult? _lockedCheck;
  Size _size = Size.zero;

  /// Where Export writes; a test seam.
  @visibleForTesting
  Future<Directory> Function() exportRoot = getApplicationDocumentsDirectory;

  /// The lab always runs the photo check, so its numbers show even when the
  /// app has it switched off; it keeps the raw frame for Export.
  Future<PhotoCheckResult> _photoCheck(RawFrame full, IntRect crop) async {
    _lockedRaw = full;
    _lockedCrop = crop;
    final r = await PhotoCheck.run(full, crop);
    _lockedCheck = r;
    return r;
  }

  /// Labels the next Export: a photo of a screen, or a real one.
  void setRecaptured(bool value) => emit(state.copyWith(recaptured: value));

  /// Sets the locked frame as a scan would; for tests.
  @visibleForTesting
  void debugLocked({
    required File frame,
    required OcrSnapshot snapshot,
    RawFrame? raw,
    IntRect? crop,
    PhotoCheckResult? check,
  }) {
    _lockedFrame = frame;
    _lockedSnapshot = snapshot;
    _lockedRaw = raw;
    _lockedCrop = crop;
    _lockedCheck = check;
  }

  Future<void> setMode(LabMode mode) async {
    if (mode == state.mode) return;
    emit(state.copyWith(mode: mode, clearLocked: true, fields: const {}));
    if (state.running) await start(_size);
  }

  Future<void> setPreset(ResolutionPreset preset) async {
    if (preset == state.preset) return;
    await _halt();
    await camera.close();
    emit(state.copyWith(preset: preset, running: false));
    if (_size != Size.zero) await start(_size);
  }

  Future<void> start(Size previewSize) async {
    _size = previewSize;
    await _halt();
    _ocrMs.clear();
    _uiMicros.clear();
    _stamps.clear();
    _lockedFrame = null;
    _lockedSnapshot = null;
    _lockedRaw = null;
    _lockedCrop = null;
    _lockedCheck = null;
    try {
      final permission = await camera.requestPermission();
      if (permission != CameraPermissionResult.granted) {
        emit(state.copyWith(error: 'camera permission: ${permission.name}'));
        return;
      }
      await camera.open(preset: state.preset);
    } catch (e) {
      emit(state.copyWith(error: '$e'));
      return;
    }
    final dashboard = state.mode == LabMode.dashboard;
    final MeterScanPipeline<Object?> pipeline = dashboard
        // The lab always reads the gauge, so it can be tried before the
        // flag is on (R48).
        ? MeterScanPipeline<DashboardCandidate>(
                source: camera,
                engineFactory: _engines.create,
                parse: const DashboardTextParser().parse,
                enrich: readGaugeOf,
                stabilizer: ReadingStabilizer.dashboard(readGauge: true),
                writeEvidence: defaultEvidenceWriter,
                photoCheck: _photoCheck,
                preRotateCrops: defaultTargetPlatform == TargetPlatform.iOS,
              )
              as MeterScanPipeline<Object?>
        : MeterScanPipeline<PumpCandidate>(
                source: camera,
                engineFactory: _engines.create,
                parse: const PumpTextParser().parse,
                stabilizer: ReadingStabilizer.pump(),
                writeEvidence: defaultEvidenceWriter,
                photoCheck: _photoCheck,
                preRotateCrops: defaultTargetPlatform == TargetPlatform.iOS,
              )
              as MeterScanPipeline<Object?>;
    _pipeline = pipeline;
    emit(state.copyWith(running: true, clearLocked: true, fields: const {}));
    _statsSub = pipeline.stats.listen(_onStats);
    _sub = pipeline
        .start(
          box: dashboard ? GuideBox.dashboardWithGauge : GuideBox.pump,
          previewSize: previewSize,
          sessionId: 'lab',
          step: dashboard ? 'dashboard-before' : 'pump-reading',
        )
        .listen(
          _onUpdate,
          onError: (Object e) =>
              emit(state.copyWith(running: false, error: '$e')),
        );
  }

  void _onStats(FrameStats s) {
    _ocrMs.add(s.ocrMillis);
    _uiMicros.add(s.uiMicros);
    final now = DateTime.now();
    _stamps.add(now);
    _stamps.removeWhere((t) => now.difference(t).inMilliseconds > 3000);
    final fps = _stamps.length / 3.0;
    emit(
      state.copyWith(
        processed: s.processed,
        dropped: s.dropped,
        fps: fps,
        ocrMillisP50: percentile(_ocrMs, 0.5),
        uiMillisP90: percentile(_uiMicros, 0.9) / 1000,
      ),
    );
  }

  void _onUpdate(PipelineUpdate<Object?> u) {
    final locked = u.locked;
    if (locked == null) {
      emit(state.copyWith(fields: u.fields));
      return;
    }
    _lockedFrame = u.evidence?.file;
    _lockedSnapshot = u.snapshot;
    final text = switch (locked) {
      DashboardCandidate c =>
        'odometer ${c.odometerKm} km, range ${c.dteKm ?? '-'} km, '
            'gauge ${c.gauge == null ? '-' : '${c.gauge!.eighths}/8'}',
      PumpCandidate c =>
        'liters ${c.litersMl / 1000}, price ${c.unitPriceMilli / 1000}, '
            'total ${c.totalHalalas / 100}',
      _ => '$locked',
    };
    final check = u.photoCheck;
    final peaks = check.peakRatios.map((p) => p.toStringAsFixed(1)).join(' ');
    emit(
      state.copyWith(
        fields: u.fields,
        lockedText: text,
        running: false,
        photoCheckText:
            '${check.suspected ? 'SUSPECTED' : 'clean'} · grid '
            '${check.gridPatches}/${check.usablePatches} (T1 ${PhotoCheck.t1}) '
            '· band ${check.bandRatio.toStringAsFixed(1)} (T2 ${PhotoCheck.t2})'
            '\npeaks $peaks',
      ),
    );
  }

  /// Reads an NFC tag and shows its UID (the id an admin pairs to a car).
  Future<void> readTag() async {
    if (state.readingTag) return;
    emit(state.copyWith(readingTag: true));
    try {
      final id = await _tags.readTagId();
      emit(state.copyWith(readingTag: false, tagId: id ?? 'no tag read'));
    } catch (e) {
      emit(state.copyWith(readingTag: false, error: 'tag: $e'));
    }
  }

  /// Writes the last locked frame to the documents folder.
  Future<void> export() async {
    final frame = _lockedFrame;
    final snap = _lockedSnapshot;
    if (frame == null || snap == null) {
      emit(state.copyWith(error: 'nothing locked to export yet'));
      return;
    }
    try {
      final docs = await exportRoot();
      final dir = Directory(
        '${docs.path}/fuel_lab/${DateTime.now().millisecondsSinceEpoch}',
      )..createSync(recursive: true);
      await frame.copy('${dir.path}/frame.jpg');
      File('${dir.path}/ocr.json').writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(snap.toJson()),
      );
      File('${dir.path}/expected.json').writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert({
          'kind': state.mode.name,
          'expected': <String, dynamic>{},
          'recaptured': state.recaptured,
        }),
      );
      final raw = _lockedRaw;
      final crop = _lockedCrop;
      if (raw != null && crop != null) {
        final png = await Isolate.run(() => LumaPlane.of(raw).toPng());
        File('${dir.path}/frame_luma.png').writeAsBytesSync(png);
        File('${dir.path}/photo_check.json').writeAsStringSync(
          const JsonEncoder.withIndent(
            '  ',
          ).convert({'crop': crop.toJson(), 'result': ?_lockedCheck?.toJson()}),
        );
      }
      emit(state.copyWith(exportedTo: dir.path));
    } catch (e) {
      emit(state.copyWith(error: '$e'));
    }
  }

  Future<void> _halt() async {
    await _sub?.cancel();
    _sub = null;
    await _statsSub?.cancel();
    _statsSub = null;
    await _pipeline?.dispose();
    _pipeline = null;
  }

  @override
  Future<void> close() async {
    await _halt();
    await camera.close();
    return super.close();
  }
}
