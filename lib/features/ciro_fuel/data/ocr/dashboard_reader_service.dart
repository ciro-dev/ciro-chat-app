import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/services/scan_camera.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/readings.dart';
import '../../domain/entities/scan_progress.dart';
import '../../domain/services/dashboard_reader.dart';
import '../../domain/services/guide_box.dart';
import '../../domain/services/qr_image_reader.dart';
import 'dashboard_text_parser.dart';
import 'evidence_writer.dart';
import 'frame_gate.dart';
import 'gauge_reader.dart';
import 'meter_scan_pipeline.dart';
import 'ocr_engine.dart';
import 'ocr_snapshot.dart';
import 'pixel_source.dart';
import 'reading_stabilizer.dart';

/// Odometer and D.T.E. from the camera, on [MeterScanPipeline].
@Injectable(as: DashboardReader)
class DashboardReaderService implements DashboardReader {
  DashboardReaderService(this._camera, this._engines, this._qr);

  final ScanCamera _camera;
  final OcrEngineFactory _engines;
  final QrImageReader _qr;

  /// Test seams.
  @visibleForTesting
  EvidenceWriter? evidenceWriter;
  @visibleForTesting
  FrameGate? gate;
  @visibleForTesting
  bool? preRotateCrops;

  /// Reads the fuel gauge into a step 1 candidate (R48); [readGaugeOf]
  /// unless a test sets it.
  @visibleForTesting
  CandidateEnricher<DashboardCandidate>? gaugeReader;

  /// The photo check (R47); [defaultPhotoCheck] unless a test sets it.
  @visibleForTesting
  PhotoCheckRunner? photoCheck = defaultPhotoCheck;

  MeterScanPipeline<DashboardCandidate>? _pipeline;

  @override
  Stream<ScanProgress<DashboardReading>> start(
    GuideBox box, {
    required Size previewSize,
    required bool readQr,
    bool readGauge = false,
    bool sideways = false,
    required String sessionId,
    required String step,
  }) async* {
    await stop();
    final pipeline = MeterScanPipeline<DashboardCandidate>(
      source: _camera,
      engineFactory: _engines.create,
      parse: const DashboardTextParser().parse,
      stabilizer: ReadingStabilizer.dashboard(readGauge: readGauge),
      writeEvidence: evidenceWriter ?? defaultEvidenceWriter,
      boxesOf: (c) => {
        MarkedValue.odometer: ?c.odometerBox,
        MarkedValue.dte: ?c.dteBox,
        MarkedValue.fuelGauge: ?c.gauge?.needleBox,
      },
      enrich: readGauge ? (gaugeReader ?? readGaugeOf) : null,
      photoCheck: photoCheck,
      gate: gate,
      preRotateCrops:
          preRotateCrops ?? defaultTargetPlatform == TargetPlatform.iOS,
    );
    _pipeline = pipeline;
    await for (final u in pipeline.start(
      box: sideways ? box.onPortraitPreview : box,
      previewSize: previewSize,
      sessionId: sessionId,
      step: step,
      turnDegrees: sideways ? GuideBox.sidewaysTurnDegrees : 0,
    )) {
      final locked = u.locked;
      if (locked == null) {
        yield ScanProgress<DashboardReading>(
          fields: u.fields,
          textTooSmall: u.textTooSmall,
        );
        continue;
      }
      final evidence = u.evidence!;
      QrRead? qr;
      if (readQr) {
        try {
          qr = await _qr.readQr(evidence.file.path);
        } catch (e) {
          debugPrint('[DashboardReader] QR read failed: $e');
        }
      }
      final ocrRaw = u.ocrRaw ?? '';
      final marks = [...u.marks, ?qr?.box];
      yield ScanProgress<DashboardReading>(
        fields: u.fields,
        locked: DashboardReading(
          odometerKm: locked.odometerKm,
          dteKm: locked.dteKm,
          gauge: locked.gauge == null
              ? null
              : GaugeLevel(locked.gauge!.eighths),
          qrValue: qr?.value,
          ocrRaw: ocrRaw,
          marks: marks,
          photoSuspected: u.photoSuspected,
        ),
        evidence: EvidencePhoto(
          filePath: evidence.file.path,
          ocrRaw: ocrRaw,
          capturedAt: evidence.capturedAt,
        ),
        marks: marks,
      );
    }
  }

  @override
  Future<void> stop() async {
    final p = _pipeline;
    _pipeline = null;
    await p?.stop();
  }
}

/// The fuel gauge of one step 1 frame (R48).
DashboardCandidate readGaugeOf(
  DashboardCandidate candidate,
  OcrSnapshot snapshot,
  PixelSource pixels,
) => candidate.withGauge(GaugeReader.read(snapshot, pixels));
