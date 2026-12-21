import 'dart:async';
import 'dart:io';

import 'package:ciro_chat_app/core/theme/app_constants.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/dashboard_reader_service.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/dashboard_text_parser.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/gauge_reader.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/meter_scan_pipeline.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_snapshot.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/photo_check.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/pixel_source.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/scan_progress.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/value_mark.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/services/guide_box.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'reader_test_harness.dart';

OcrSnapshot odo([int km = 152340, int? dte = 80]) => OcrSnapshot([
  inside('ODO $km km', 0),
  if (dte != null) inside('DTE $dte km', 1),
]);

/// A line 18 px tall, big enough to read (R51); `inside` lines are 10 px.
OcrLine tall(String text, int row) =>
    OcrLine(text, IntRect(4, 4 + row * 20, 70, 22 + row * 20));

void main() {
  late Directory tmp;
  late FakeScanCamera camera;
  late FakeEvidence evidence;
  late TestClock clock;
  late FakeQr qr;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('dash_reader');
    camera = FakeScanCamera();
    evidence = FakeEvidence(tmp);
    clock = TestClock();
    qr = FakeQr('ciro-fuel:car:ABC123');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  DashboardReaderService reader(FakeOcrEngine engine) =>
      DashboardReaderService(camera, FakeEngines(engine), qr)
        ..evidenceWriter = evidence.write
        ..gate = clock.gate()
        ..preRotateCrops = false;

  /// Starts a scan and returns the events collected so far.
  ({
    List<ScanProgress<DashboardReading>> events,
    List<Object> errors,
    Future<void> done,
  })
  run(
    DashboardReaderService r, {
    bool readQr = true,
    bool readGauge = false,
    bool sideways = false,
  }) {
    final events = <ScanProgress<DashboardReading>>[];
    final errors = <Object>[];
    final done = Completer<void>();
    r
        .start(
          sideways ? GuideBox.dashboardSideways : GuideBox.dashboard,
          previewSize: previewSize,
          readQr: readQr,
          readGauge: readGauge,
          sideways: sideways,
          sessionId: 'sess',
          step: 'dashboard-before',
        )
        .listen(events.add, onError: errors.add, onDone: done.complete);
    return (events: events, errors: errors, done: done.future);
  }

  Future<void> feed(int n, {int from = 1}) async {
    for (var i = 0; i < n; i++) {
      clock.tick();
      camera.push(nv21Frame(from + i));
      await settle();
    }
  }

  group('fuel gauge (R48, FR-048)', () {
    const needle = IntRect(10, 20, 30, 60);

    /// A gauge reader that returns [levels] in turn (null: not read) and
    /// records what it was given.
    ({List<PixelSource> pixels, List<OcrSnapshot> snapshots}) fakeGauge(
      DashboardReaderService r,
      List<int?> levels,
    ) {
      final pixels = <PixelSource>[];
      final snapshots = <OcrSnapshot>[];
      var i = 0;
      r.gaugeReader = (c, snap, px) {
        pixels.add(px);
        snapshots.add(snap);
        final l = levels[i < levels.length ? i : levels.length - 1];
        i++;
        return c.withGauge(
          l == null ? null : GaugeCandidate(eighths: l, needleBox: needle),
        );
      };
      return (pixels: pixels, snapshots: snapshots);
    }

    test('off: the gauge is never read', () async {
      final r = reader(FakeOcrEngine([odo()]));
      final seen = fakeGauge(r, [3]);
      final out = run(r);
      await settle();
      await feed(3);
      expect(seen.pixels, isEmpty);
      expect(out.events.last.locked?.gauge, isNull);
      expect(out.events.last.fields.containsKey(ScanField.fuelGauge), isFalse);
    });

    test('a steady gauge locks with the other values, with its mark', () async {
      final r = reader(FakeOcrEngine([odo()]));
      final seen = fakeGauge(r, [3]);
      final out = run(r, readGauge: true);
      await settle();
      await feed(3);
      final last = out.events.last;
      expect(last.locked?.gauge, const GaugeLevel(3));
      expect(last.locked?.dteKm, 80);
      expect(last.fields[ScanField.fuelGauge], ScanFieldState.locked);
      expect(last.marks.map((m) => m.value), contains(MarkedValue.fuelGauge));
      // The crop, upright: the landscape buffer is turned by 90°, and the
      // reader sees the text that falls inside it.
      final px = seen.pixels.first as UprightCrop;
      expect(px.width, px.frame.height);
      expect(px.height, px.frame.width);
      expect(seen.snapshots.first.lines, isNotEmpty);
    });

    test('a flickering gauge: locks without it, keeping the D.T.E.', () async {
      final r = reader(FakeOcrEngine([odo()]));
      fakeGauge(r, [2, 3, 2, 3, 2, 3, 2, 3]);
      final out = run(r, readGauge: true);
      await settle();
      await feed(5);
      expect(out.events.where((e) => e.isLocked), isEmpty);
      await feed(1, from: 6);
      final locked = out.events.last.locked;
      expect(locked, isNotNull);
      expect(locked!.gauge, isNull);
      expect(locked.dteKm, 80);
      expect(
        out.events.last.marks.map((m) => m.value),
        isNot(contains(MarkedValue.fuelGauge)),
      );
    });

    test('no gauge in the box: locks on the odometer as before', () async {
      final r = reader(FakeOcrEngine([odo()]));
      fakeGauge(r, [null]);
      final out = run(r, readGauge: true);
      await settle();
      await feed(3);
      expect(out.events.last.locked?.odometerKm, 152340);
      expect(out.events.last.locked?.gauge, isNull);
    });

    test('a gauge reader that throws costs only the gauge', () async {
      final r = reader(FakeOcrEngine([odo()]))
        ..gaugeReader = (_, _, _) => throw StateError('pixels');
      final out = run(r, readGauge: true);
      await settle();
      await feed(3);
      expect(out.errors, isEmpty);
      expect(out.events.last.locked?.odometerKm, 152340);
      expect(out.events.last.locked?.gauge, isNull);
    });

    test('frames without an odometer are not read for the gauge', () async {
      final r = reader(FakeOcrEngine([const OcrSnapshot([])]));
      final seen = fakeGauge(r, [3]);
      run(r, readGauge: true);
      await settle();
      await feed(3);
      expect(seen.pixels, isEmpty);
    });

    test('readGaugeOf on a real crop with no marks adds no gauge', () {
      const c = DashboardCandidate(odometerKm: 1000);
      expect(readGaugeOf(c, OcrSnapshot.empty, RgbImage(40, 40)).gauge, isNull);
    });
  });

  group('photo check (R47, FR-090)', () {
    PhotoCheckResult verdict(bool suspected) => PhotoCheckResult(
      suspected: suspected,
      usablePatches: 8,
      gridPatches: suspected ? 8 : 0,
      bandRatio: 1,
    );

    test('runs once on the locked raw frame, with the box in buffer pixels, '
        'before the evidence is written', () async {
      final order = <String>[];
      final markers = <int>[];
      final crops = <IntRect>[];
      final r = reader(FakeOcrEngine([odo()]))
        ..evidenceWriter = (frame, rot, id, step) async {
          order.add('evidence');
          return evidence.write(frame, rot, id, step);
        }
        ..photoCheck = (full, crop) async {
          order.add('check');
          markers.add(full.bytes[0]);
          crops.add(crop);
          return verdict(true);
        };
      final out = run(r);
      await settle();
      await feed(3);
      expect(order, ['check', 'evidence']);
      expect(markers, [3]);
      expect(crops.single.width, greaterThan(0));
      expect(crops.single.right, lessThanOrEqualTo(frameW));
      expect(out.events.last.locked?.photoSuspected, isTrue);
    });

    test('a clean frame locks as not suspected', () async {
      final r = reader(FakeOcrEngine([odo()]))
        ..photoCheck = (_, _) async => verdict(false);
      final out = run(r);
      await settle();
      await feed(3);
      expect(out.events.last.locked?.photoSuspected, isFalse);
    });

    test('a check that fails is no evidence: not suspected', () async {
      final r = reader(FakeOcrEngine([odo()]))
        ..photoCheck = (_, _) async => throw StateError('isolate');
      final out = run(r);
      await settle();
      await feed(3);
      expect(out.errors, isEmpty);
      expect(out.events.last.locked?.photoSuspected, isFalse);
      expect(evidence.files, hasLength(1));
    });

    // Its thresholds come from synthetic frames, and a suspected lock has
    // nowhere to go until the owner review exists: off until T329 and
    // T334–T337 (`--dart-define=FUEL_PHOTO_CHECK=true` to try it).
    test('off by default', () {
      expect(AppConstants.kFuelPhotoCheck, isFalse);
      expect(defaultPhotoCheck, isNull);
      expect(reader(FakeOcrEngine([odo()])).photoCheck, isNull);
    });

    test('switched off: no check', () async {
      final r = reader(FakeOcrEngine([odo()]))..photoCheck = null;
      final out = run(r);
      await settle();
      await feed(3);
      expect(out.events.last.locked?.photoSuspected, isFalse);
    });
  });

  test('frames are dropped while busy', () async {
    final engine = FakeOcrEngine([odo()])..block = Completer<void>();
    final r = reader(engine);
    run(r);
    await settle();
    for (var i = 1; i <= 4; i++) {
      clock.tick();
      camera.push(nv21Frame(i));
      await settle();
    }
    expect(engine.calls, 1, reason: 'one in flight; the rest were dropped');
    engine.block!.complete();
    await settle();
    // Nothing queued: after release, no frame is waiting.
    expect(engine.calls, 1);
  });

  test(
    'only changes are emitted: field states, or the move-closer hint',
    () async {
      // Text big enough, so the hint stays off (R51).
      final engine = FakeOcrEngine([
        OcrSnapshot([tall('ODO 152340 km', 0)]),
      ]);
      final out = run(reader(engine));
      await settle();
      await feed(3);
      // reading → (same, not emitted) → locked
      expect(out.events.length, 2);
      expect(
        out.events.first.fields[ScanField.odometer],
        ScanFieldState.reading,
      );
      expect(out.events.last.fields[ScanField.odometer], ScanFieldState.locked);
      expect(out.events.last.locked, isNotNull);
    },
  );

  group('move-closer hint (R51)', () {
    // `845` is no odometer, so the fields never change after frame 1.
    final small = OcrSnapshot([inside('845', 0)]);
    final big = OcrSnapshot([tall('845', 0)]);

    test(
      'small text turns it on after 2 frames, with no field change',
      () async {
        final out = run(reader(FakeOcrEngine([small])));
        await settle();
        await feed(1);
        expect(out.events.single.textTooSmall, isFalse);
        await feed(1, from: 2);
        expect(out.events, hasLength(2));
        expect(out.events.last.textTooSmall, isTrue);
        expect(out.events.last.fields, out.events.first.fields);
        await feed(2, from: 3);
        expect(out.events, hasLength(2), reason: 'no change, no update');
      },
    );

    test('big text turns it off again after 2 frames', () async {
      final out = run(reader(FakeOcrEngine([small, small, big, big])));
      await settle();
      await feed(4);
      expect(
        [for (final e in out.events) e.textTooSmall],
        [false, true, false],
      );
    });

    test('a frame with no text leaves it as it is', () async {
      final out = run(reader(FakeOcrEngine([small, small, OcrSnapshot.empty])));
      await settle();
      await feed(3);
      expect(out.events.last.textTooSmall, isTrue);
    });

    test('a lock of small text still locks', () async {
      final out = run(reader(FakeOcrEngine([odo()])));
      await settle();
      await feed(3);
      expect(out.events.last.locked?.odometerKm, 152340);
    });
  });

  group('debug log of the recognized text', () {
    late List<String> logs;
    late DebugPrintCallback saved;

    setUp(() {
      logs = [];
      saved = debugPrint;
      debugPrint = (String? m, {int? wrapWidth}) => logs.add(m ?? '');
    });
    tearDown(() => debugPrint = saved);

    List<String> ocrLogs() => [
      for (final l in logs)
        if (l.contains('] ocr ')) l,
    ];

    test('each new text once, with its place, height and reading', () async {
      final out = run(reader(FakeOcrEngine([odo(), odo(), odo()])));
      await settle();
      await feed(3);
      expect(out.events.last.locked, isNotNull);
      expect(ocrLogs(), hasLength(1));
      final line = ocrLogs().single;
      expect(line, contains('"ODO 152340 km" @4,4 h10'));
      expect(line, contains('"DTE 80 km" @4,16 h10'));
      expect(line, contains('odo: 152340'));
      expect(line, contains('text too small'));
      expect(logs.where((l) => l.contains('] locked: ')), hasLength(1));
    });

    test('a frame with no text or no reading says so', () async {
      run(
        reader(
          FakeOcrEngine([
            OcrSnapshot.empty,
            OcrSnapshot([inside('845', 0)]),
          ]),
        ),
      );
      await settle();
      await feed(2);
      expect(ocrLogs(), [
        contains('(no text) → no reading'),
        allOf(contains('"845"'), contains('→ no reading')),
      ]);
    });
  });

  test('lines outside the crop are dropped', () async {
    final engine = FakeOcrEngine([
      OcrSnapshot([outside('ODO 152340 km')]),
    ]);
    final out = run(reader(engine));
    await settle();
    await feed(5);
    expect(out.events.every((e) => e.locked == null), isTrue);
    expect(out.events.length, 1);
    expect(
      out.events.single.fields[ScanField.odometer],
      ScanFieldState.notFound,
    );
  });

  test(
    'on lock the frame stream is cancelled and the third frame is encoded',
    () async {
      final engine = FakeOcrEngine([odo(), odo(), odo()]);
      final out = run(reader(engine));
      await settle();
      await feed(3);
      // A frame arriving after the lock must not become the evidence.
      clock.tick();
      camera.push(nv21Frame(4));
      await settle();
      expect(camera.cancels, 1);
      expect(evidence.markers, [
        3,
      ], reason: 'the third equal frame, not the latest');
      expect(evidence.rotations, [90]);
      await out.done;
      expect(engine.closed, isTrue);
      final locked = out.events.last;
      expect(locked.locked?.odometerKm, 152340);
      expect(locked.locked?.dteKm, 80);
      expect(locked.evidence?.filePath, evidence.files.single.path);
      expect(locked.evidence?.ocrRaw, 'ODO 152340 km\nDTE 80 km');
      expect(locked.locked?.ocrRaw, 'ODO 152340 km\nDTE 80 km');
    },
  );

  group('held sideways (R53)', () {
    test('upright: the text is turned by the sensor only', () async {
      final engine = FakeOcrEngine([odo(), odo(), odo()]);
      final out = run(reader(engine));
      await settle();
      await feed(3);
      await out.done;
      expect(engine.rotations, [90, 90, 90]);
      expect(evidence.rotations, [90]);
    });

    test('sideways: the box lies across the portrait preview, and the '
        'text, the gauge pixels and the photo are turned 270° more', () async {
      final engine = FakeOcrEngine([odo(), odo(), odo()]);
      final r = reader(engine);
      final sizes = <(int, int)>[];
      r.gaugeReader = (c, snap, px) {
        sizes.add((px.width, px.height));
        return c;
      };
      final out = run(r, readGauge: true, sideways: true);
      await settle();
      await feed(3);
      await out.done;
      // The landscape buffer is upright for a phone on its side, top left.
      expect(engine.rotations, [0, 0, 0]);
      expect(evidence.rotations, [0]);
      expect(out.events.last.locked?.odometerKm, 152340);
      // The cluster box is wide once turned: 106 × 46 of the 160 × 90
      // buffer under a 360 × 640 preview.
      expect(sizes.first, (106, 46));
    });
  });

  test('ocrRaw is capped at 4,000 characters', () async {
    final long = OcrSnapshot([
      inside('ODO 152340 km', 0),
      inside('x' * 5000, 1),
    ]);
    final engine = FakeOcrEngine([long]);
    final out = run(reader(engine));
    await settle();
    await feed(3);
    expect(out.events.last.evidence!.ocrRaw.length, 4000);
  });

  test('readQr adds qrValue from the evidence JPEG', () async {
    final engine = FakeOcrEngine([odo()]);
    final out = run(reader(engine));
    await settle();
    await feed(3);
    expect(out.events.last.locked?.qrValue, 'ciro-fuel:car:ABC123');
    expect(qr.paths, [evidence.files.single.path]);
  });

  test('the lock carries the values\' marks and the QR box (R39)', () async {
    final qrBox = ValueMark.fromFractions(
      MarkedValue.ciroCode,
      left: 0.1,
      top: 0.1,
      width: 0.2,
      height: 0.1,
    )!;
    qr = FakeQr('ciro-fuel:car:ABC123', box: qrBox);
    final engine = FakeOcrEngine([odo()]);
    final out = run(reader(engine));
    await settle();
    await feed(3);
    final last = out.events.last;
    final kinds = last.marks.map((m) => m.value).toList();
    expect(kinds, [
      MarkedValue.odometer,
      MarkedValue.dte,
      MarkedValue.ciroCode,
    ]);
    expect(last.locked!.marks, last.marks);
    for (final m in last.marks) {
      expect(m.left + m.width, lessThanOrEqualTo(1 + 1e-9));
      expect(m.top + m.height, lessThanOrEqualTo(1 + 1e-9));
    }
    expect(last.marks.last, qrBox);
  });

  test('before the lock no marks are sent', () async {
    final engine = FakeOcrEngine([odo()]);
    final out = run(reader(engine));
    await settle();
    await feed(1);
    expect(
      out.events.where((e) => !e.isLocked).every((e) => e.marks.isEmpty),
      isTrue,
    );
  });

  test('without readQr the QR reader is not called', () async {
    final engine = FakeOcrEngine([odo()]);
    final out = run(reader(engine), readQr: false);
    await settle();
    await feed(3);
    expect(out.events.last.locked?.qrValue, isNull);
    expect(qr.paths, isEmpty);
  });

  test('one ML Kit error skips that frame', () async {
    final engine = FakeOcrEngine([Exception('boom'), odo(), odo(), odo()]);
    final out = run(reader(engine));
    await settle();
    await feed(4);
    expect(out.events.last.locked, isNotNull);
    expect(out.errors, isEmpty);
  });

  test('three errors in a row end the stream with OcrUnavailable', () async {
    final engine = FakeOcrEngine([Exception('boom')]);
    final out = run(reader(engine));
    await settle();
    await feed(3);
    await out.done;
    expect(out.errors.single, isA<OcrUnavailable>());
    expect(engine.closed, isTrue);
  });

  test('an error between good frames resets the error count', () async {
    final engine = FakeOcrEngine([
      Exception('a'),
      Exception('b'),
      odo(),
      Exception('c'),
      Exception('d'),
      odo(),
    ]);
    final out = run(reader(engine));
    await settle();
    await feed(6);
    expect(out.errors, isEmpty);
  });

  test('stop() closes the engine and deletes no files', () async {
    final engine = FakeOcrEngine([odo()]);
    final r = reader(engine);
    final out = run(r);
    await settle();
    await feed(3);
    final file = evidence.files.single;
    await r.stop();
    expect(engine.closed, isTrue);
    expect(file.existsSync(), isTrue);
    await out.done;
  });

  test('stop() mid-scan cancels the camera stream', () async {
    final engine = FakeOcrEngine([odo()]);
    final r = reader(engine);
    run(r);
    await settle();
    await feed(1);
    await r.stop();
    expect(camera.cancels, 1);
    expect(engine.closed, isTrue);
  });
}
