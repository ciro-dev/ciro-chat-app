import 'dart:async';
import 'dart:io';
import 'dart:ui' show Offset, Size;

import 'package:camera/camera.dart' show ResolutionPreset;
import 'package:ciro_chat_app/core/services/scan_camera.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/scan_progress.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/services/dashboard_reader.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/services/guide_box.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/services/pump_reader.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/reading_lock_feedback.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_session.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/fuel_session_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/stations_repository.dart';
import 'package:mocktail/mocktail.dart';

class MockScanCamera extends Mock implements ScanCamera {}

class MockFeedback extends Mock implements ReadingLockFeedback {}

class MockSessionRepo extends Mock implements FuelSessionRepository {}

class MockStationsRepo extends Mock implements StationsRepository {}

/// A repository with nothing cached, so the context is empty unless a test
/// stubs `cachedActive`.
MockSessionRepo mockSessionRepo({StartedSession? cached}) {
  final r = MockSessionRepo();
  when(r.cachedActive).thenAnswer((_) async => cached);
  when(() => r.saveTankLevelBefore(any(), any())).thenAnswer((_) async {});
  return r;
}

MockStationsRepo mockStationsRepo() {
  final r = MockStationsRepo();
  when(r.watchPrices).thenAnswer((_) => Stream.value(null));
  return r;
}

/// Collects calls in order, so tests can assert the close() sequence.
class CallLog {
  final entries = <String>[];
  void add(String e) => entries.add(e);
}

MockScanCamera mockCamera(CallLog log) {
  final cam = MockScanCamera();
  when(
    cam.requestPermission,
  ).thenAnswer((_) async => CameraPermissionResult.granted);
  registerFallbackValue(ResolutionPreset.high);
  when(
    () => cam.open(preset: any(named: 'preset')),
  ).thenAnswer((_) async => log.add('camera.open'));
  when(cam.close).thenAnswer((_) async => log.add('camera.close'));
  when(() => cam.setTorch(any())).thenAnswer((_) async {});
  when(cam.maxZoom).thenAnswer((_) async => 8.0);
  registerFallbackValue(Offset.zero);
  when(() => cam.focusAt(any())).thenAnswer((_) async => true);
  when(
    () => cam.setZoom(any()),
  ).thenAnswer((i) async => i.positionalArguments.first as double);
  return cam;
}

MockFeedback mockFeedback() {
  final f = MockFeedback();
  when(f.lock).thenAnswer((_) async {});
  return f;
}

class FakeDashboardReader implements DashboardReader {
  FakeDashboardReader(this.log);

  final CallLog log;
  StreamController<ScanProgress<DashboardReading>>? controller;
  int starts = 0;
  bool? lastReadQr;
  bool? lastReadGauge;
  bool? lastSideways;
  GuideBox? lastBox;
  String? lastStep;

  @override
  Stream<ScanProgress<DashboardReading>> start(
    GuideBox box, {
    required Size previewSize,
    required bool readQr,
    bool readGauge = false,
    bool sideways = false,
    required String sessionId,
    required String step,
  }) {
    starts++;
    lastReadQr = readQr;
    lastReadGauge = readGauge;
    lastSideways = sideways;
    lastBox = box;
    lastStep = step;
    controller = StreamController<ScanProgress<DashboardReading>>(
      onCancel: () => log.add('sub.cancel'),
    );
    return controller!.stream;
  }

  @override
  Future<void> stop() async => log.add('reader.stop');
}

class FakePumpReader implements PumpReader {
  FakePumpReader(this.log);

  final CallLog log;
  StreamController<ScanProgress<PumpReading>>? controller;
  int starts = 0;

  @override
  Stream<ScanProgress<PumpReading>> start(
    GuideBox box, {
    required Size previewSize,
    required String sessionId,
  }) {
    starts++;
    controller = StreamController<ScanProgress<PumpReading>>(
      onCancel: () => log.add('sub.cancel'),
    );
    return controller!.stream;
  }

  @override
  Future<void> stop() async => log.add('reader.stop');
}

const testPreview = Size(360, 640);

const dashboardReading = DashboardReading(odometerKm: 152340, dteKm: 80);
const pumpReading = PumpReading(
  litersMl: 44720,
  litersDecimals: 2,
  unitPriceMilli: 2330,
  totalHalalas: 10420,
);

EvidencePhoto evidenceAt(String path) => EvidencePhoto(
  filePath: path,
  ocrRaw: 'raw',
  capturedAt: DateTime(2026, 1, 1),
);

/// A real file the Cubit may delete.
File evidenceFile(Directory dir, String name) =>
    File('${dir.path}/$name.jpg')..writeAsBytesSync([0xFF, 0xD8, 0xFF]);

const scanning = {ScanField.odometer: ScanFieldState.reading};

/// Mocktail needs a fallback for each type used with `any()`.
void registerCaptureFallbacks() {
  registerFallbackValue(dashboardReading);
  registerFallbackValue(pumpReading);
  registerFallbackValue(evidenceAt('/x.jpg'));
  registerFallbackValue(FuelType.gasoline95);
  registerFallbackValue(CaptureStep.pump);
}
