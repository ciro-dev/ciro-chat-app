import 'dart:async';
import 'dart:io';

import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_snapshot.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/photo_check.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/pump_reader_service.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/scan_progress.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/services/guide_box.dart';
import 'package:flutter_test/flutter_test.dart';

import 'reader_test_harness.dart';

OcrSnapshot pump({String total = '104.20', String liters = '44.72'}) =>
    OcrSnapshot([
      inside('SALE SAR $total', 0),
      inside('LITRES $liters', 1),
      inside('PRICE 2.33', 2),
    ]);

void main() {
  late Directory tmp;
  late FakeScanCamera camera;
  late FakeEvidence evidence;
  late TestClock clock;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('pump_reader');
    camera = FakeScanCamera();
    evidence = FakeEvidence(tmp);
    clock = TestClock();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  PumpReaderService reader(FakeOcrEngine engine) =>
      PumpReaderService(camera, FakeEngines(engine))
        ..evidenceWriter = evidence.write
        ..gate = clock.gate()
        ..preRotateCrops = false;

  List<ScanProgress<PumpReading>> run(PumpReaderService r) {
    final events = <ScanProgress<PumpReading>>[];
    r
        .start(GuideBox.pump, previewSize: previewSize, sessionId: 'sess')
        .listen(events.add, onError: (_) {});
    return events;
  }

  Future<void> feed(int n) async {
    for (var i = 1; i <= n; i++) {
      clock.tick();
      camera.push(nv21Frame(i));
      await settle();
    }
  }

  test('locks when liters, price and total are equal for 3 frames', () async {
    final engine = FakeOcrEngine([pump()]);
    final events = run(reader(engine));
    await settle();
    await feed(3);
    final locked = events.last;
    expect(locked.locked?.litersMl, 44720);
    expect(locked.locked?.litersDecimals, 2);
    expect(locked.locked?.unitPriceMilli, 2330);
    expect(locked.locked?.totalHalalas, 10420);
    expect(locked.locked?.ocrRaw, contains('LITRES 44.72'));
    expect(evidence.markers, [3]);
    expect(camera.cancels, 1);
    expect(engine.closed, isTrue);
  });

  test('the photo check verdict rides on the locked reading (R47)', () async {
    final markers = <int>[];
    final r = reader(FakeOcrEngine([pump()]))
      ..photoCheck = (full, crop) async {
        markers.add(full.bytes[0]);
        return const PhotoCheckResult(
          suspected: true,
          usablePatches: 6,
          gridPatches: 6,
          bandRatio: 2,
        );
      };
    final events = run(r);
    await settle();
    await feed(3);
    expect(markers, [3]);
    expect(events.last.locked?.photoSuspected, isTrue);
  });

  test('a changing total delays the lock', () async {
    final engine = FakeOcrEngine([
      pump(total: '104.20'),
      pump(total: '104.20'),
      pump(total: '104.21', liters: '44.73'),
      pump(total: '104.21', liters: '44.73'),
    ]);
    final events = run(reader(engine));
    await settle();
    await feed(3);
    expect(events.where((e) => e.locked != null), isEmpty);
  });

  test('chips for all three fields are reported', () async {
    final engine = FakeOcrEngine([pump()]);
    final events = run(reader(engine));
    await settle();
    await feed(1);
    expect(events.first.fields.keys.toSet(), {
      ScanField.liters,
      ScanField.unitPrice,
      ScanField.total,
    });
  });
}
