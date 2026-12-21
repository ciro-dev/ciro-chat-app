import 'dart:io';

import 'package:camera/camera.dart' show ResolutionPreset;

import 'package:ciro_chat_app/core/services/scan_camera.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/scan_progress.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/capture_state.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/dashboard_capture_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/services/guide_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_session.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:fpdart/fpdart.dart';

import 'package:mocktail/mocktail.dart';

import 'capture_test_helpers.dart';

void main() {
  late CallLog log;
  late MockScanCamera camera;
  late MockFeedback feedback;
  late FakeDashboardReader reader;
  late MockSessionRepo repo;
  late Directory tmp;

  setUpAll(registerCaptureFallbacks);

  setUp(() {
    log = CallLog();
    camera = mockCamera(log);
    feedback = mockFeedback();
    reader = FakeDashboardReader(log);
    repo = mockSessionRepo();
    tmp = Directory.systemTemp.createTempSync('dash_cubit');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  DashboardCaptureCubit cubit({
    DashboardCaptureMode mode = DashboardCaptureMode.before,
  }) => DashboardCaptureCubit(camera, reader, feedback, repo, mode, 'sess');

  ScanProgress<DashboardReading> lockedProgress(File f) =>
      ScanProgress<DashboardReading>(
        fields: const {ScanField.odometer: ScanFieldState.locked},
        locked: dashboardReading,
        evidence: evidenceAt(f.path),
      );

  test('Initializing → Scanning and the reader starts', () async {
    final c = cubit();
    final states = <CaptureState>[];
    c.stream.listen(states.add);
    await c.start(testPreview);
    await pumpEventQueue();
    expect(states.first, const CaptureInitializing());
    expect(states.last, const CaptureScanning());
    expect(reader.starts, 1);
    verify(() => camera.open(preset: any(named: 'preset'))).called(1);
    await c.close();
  });

  test('mode before passes readQr: true, mode after false', () async {
    final before = cubit();
    await before.start(testPreview);
    expect(reader.lastReadQr, isTrue);
    expect(reader.lastStep, 'dashboard-before');
    await before.close();
    final after = cubit(mode: DashboardCaptureMode.after);
    await after.start(testPreview);
    expect(reader.lastReadQr, isFalse);
    expect(reader.lastStep, 'dashboard-after');
    await after.close();
  });

  group('reading the fuel gauge (FR-048, R48)', () {
    test('off (the default until T344): no gauge, the usual box', () async {
      final c = cubit()..sidewaysEnabled = false;
      expect(c.gaugeReadingEnabled, isFalse);
      await c.start(testPreview);
      expect(reader.lastReadGauge, isFalse);
      expect(reader.lastBox, GuideBox.dashboard);
      await c.close();
    });

    test('on: step 1 reads it in the taller box', () async {
      final c = cubit()
        ..sidewaysEnabled = false
        ..gaugeReadingEnabled = true;
      expect(c.readsGauge, isTrue);
      await c.start(testPreview);
      expect(reader.lastReadGauge, isTrue);
      expect(reader.lastBox, GuideBox.dashboardWithGauge);
      await c.close();
    });

    test('on: step 3 never reads it', () async {
      final c = cubit(mode: DashboardCaptureMode.after)
        ..sidewaysEnabled = false
        ..gaugeReadingEnabled = true;
      expect(c.readsGauge, isFalse);
      await c.start(testPreview);
      expect(reader.lastReadGauge, isFalse);
      expect(reader.lastBox, GuideBox.dashboard);
      await c.close();
    });
  });

  group('held sideways (R53) and 1080p (R54)', () {
    test('sideways by default: the whole-cluster box, on both steps', () async {
      for (final mode in DashboardCaptureMode.values) {
        final c = cubit(mode: mode)..gaugeReadingEnabled = true;
        expect(c.sidewaysEnabled, isTrue);
        await c.start(testPreview);
        expect(reader.lastSideways, isTrue);
        expect(reader.lastBox, GuideBox.dashboardSideways);
        expect(reader.lastReadGauge, mode == DashboardCaptureMode.before);
        await c.close();
      }
    });

    test('switched off: upright, as before', () async {
      final c = cubit()..sidewaysEnabled = false;
      await c.start(testPreview);
      expect(reader.lastSideways, isFalse);
      await c.close();
    });

    test('the camera opens at 720p, or 1080p when asked', () async {
      final c = cubit();
      expect(c.hdEnabled, isFalse);
      await c.start(testPreview);
      verify(() => camera.open(preset: ResolutionPreset.high)).called(1);
      await c.close();
      final hd = cubit()..hdEnabled = true;
      await hd.start(testPreview);
      verify(() => camera.open(preset: ResolutionPreset.veryHigh)).called(1);
      await hd.close();
    });
  });

  test('permission denied', () async {
    when(
      camera.requestPermission,
    ).thenAnswer((_) async => CameraPermissionResult.denied);
    final c = cubit();
    await c.start(testPreview);
    expect(c.state, const CapturePermissionDenied());
    verifyNever(() => camera.open(preset: any(named: 'preset')));
    await c.close();
  });

  test('permission permanently denied', () async {
    when(
      camera.requestPermission,
    ).thenAnswer((_) async => CameraPermissionResult.permanentlyDenied);
    final c = cubit();
    await c.start(testPreview);
    expect(c.state, const CapturePermissionDenied(permanently: true));
    await c.close();
  });

  test('CameraAccessDenied from open() shows the permission view', () async {
    when(
      () => camera.open(preset: any(named: 'preset')),
    ).thenThrow(const CameraAccessDenied(permanently: true));
    final c = cubit();
    await c.start(testPreview);
    expect(c.state, const CapturePermissionDenied(permanently: true));
    await c.close();
  });

  test('a camera failure is cameraUnavailable', () async {
    when(
      () => camera.open(preset: any(named: 'preset')),
    ).thenThrow(const ScanCameraUnavailable('no camera'));
    final c = cubit();
    await c.start(testPreview);
    expect(c.state, const CaptureError(FuelErrorCode.cameraUnavailable));
    await c.close();
  });

  test('ScanProgress updates the field chips', () async {
    final c = cubit();
    await c.start(testPreview);
    reader.controller!.add(
      const ScanProgress<DashboardReading>(fields: scanning),
    );
    await pumpEventQueue();
    expect(c.state, const CaptureScanning(fields: scanning));
    await c.close();
  });

  group('tap to focus (R52)', () {
    test('asks the camera to focus while scanning', () async {
      final c = cubit();
      await c.start(testPreview);
      await c.focusAt(const Offset(0.3, 0.7));
      verify(() => camera.focusAt(const Offset(0.3, 0.7))).called(1);
      expect(c.state, const CaptureScanning());
      await c.close();
    });

    test('does nothing when not scanning', () async {
      final c = cubit()..readTimeout = const Duration(milliseconds: 40);
      await c.focusAt(const Offset(0.5, 0.5));
      await c.start(testPreview);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(c.state, isA<CaptureReadFailed>());
      await c.focusAt(const Offset(0.5, 0.5));
      verifyNever(() => camera.focusAt(any()));
      await c.close();
    });

    test('a camera error is not the driver\'s problem', () async {
      when(() => camera.focusAt(any())).thenThrow(StateError('closed'));
      final c = cubit();
      await c.start(testPreview);
      await c.focusAt(const Offset(0.5, 0.5));
      expect(c.state, const CaptureScanning());
      await c.close();
    });
  });

  group('move-closer hint (R51)', () {
    const small = ScanProgress<DashboardReading>(
      fields: scanning,
      textTooSmall: true,
    );

    test('follows the reader', () async {
      final c = cubit();
      await c.start(testPreview);
      reader.controller!.add(small);
      await pumpEventQueue();
      expect(
        c.state,
        const CaptureScanning(fields: scanning, textTooSmall: true),
      );
      reader.controller!.add(
        const ScanProgress<DashboardReading>(fields: scanning),
      );
      await pumpEventQueue();
      expect(c.state, const CaptureScanning(fields: scanning));
      await c.close();
    });

    test('the torch and the zoom keep it', () async {
      final c = cubit();
      await c.start(testPreview);
      reader.controller!.add(small);
      await pumpEventQueue();
      await c.toggleTorch();
      expect((c.state as CaptureScanning).textTooSmall, isTrue);
      await c.toggleZoom();
      expect((c.state as CaptureScanning).textTooSmall, isTrue);
      await c.close();
    });

    test('a new scan starts without it', () async {
      final c = cubit()..readTimeout = const Duration(milliseconds: 40);
      await c.start(testPreview);
      reader.controller!.add(small);
      await pumpEventQueue();
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(c.state, isA<CaptureReadFailed>());
      await c.rescan();
      await pumpEventQueue();
      expect(c.state, const CaptureScanning());
      await c.close();
    });
  });

  test(
    'a lock → Locked, feedback.lock() exactly once, camera released',
    () async {
      final f = evidenceFile(tmp, 'a');
      final c = cubit();
      await c.start(testPreview);
      reader.controller!.add(lockedProgress(f));
      reader.controller!.add(lockedProgress(f)); // a duplicate must not re-fire
      await pumpEventQueue();
      final s = c.state as CaptureLocked<DashboardReading>;
      expect(s.reading, dashboardReading);
      expect(s.evidence.filePath, f.path);
      verify(feedback.lock).called(1);
      verify(camera.close).called(greaterThanOrEqualTo(1));
      await c.close();
    },
  );

  Future<void> waitFor(Duration d) =>
      Future<void>.delayed(d).then((_) => pumpEventQueue());

  test('the read timer is 10 s by default', () {
    expect(cubit().readTimeout, const Duration(seconds: 10));
  });

  test('no lock in time → ReadFailed(1) and the reader stops', () async {
    final c = cubit()..readTimeout = const Duration(milliseconds: 200);
    await c.start(testPreview);
    await waitFor(const Duration(milliseconds: 80));
    expect(c.state, isA<CaptureScanning>(), reason: 'not before the timeout');
    await waitFor(const Duration(milliseconds: 300));
    expect(c.state, const CaptureReadFailed(attempts: 1, canAskOwner: false));
    expect(log.entries, contains('reader.stop'));
    await c.close();
  });

  test('after 3 attempts: ReadFailed(3) and canAskOwner is false while the '
      'capability is off', () async {
    final c = cubit()..readTimeout = const Duration(milliseconds: 40);
    await c.start(testPreview);
    for (var i = 1; i <= 3; i++) {
      await waitFor(const Duration(milliseconds: 150));
      expect(c.state, isA<CaptureReadFailed>(), reason: 'attempt $i');
      if (i < 3) {
        await c.rescan();
        await pumpEventQueue();
        expect(c.state, isA<CaptureScanning>());
      }
    }
    expect(c.state, const CaptureReadFailed(attempts: 3, canAskOwner: false));
    await c.close();
  });

  test(
    'canAskOwner turns on at 3 attempts once the capability is on',
    () async {
      final c = cubit()
        ..readTimeout = const Duration(milliseconds: 40)
        ..ownerRequestsEnabled = true;
      await c.start(testPreview);
      for (var i = 1; i <= 3; i++) {
        await waitFor(const Duration(milliseconds: 150));
        if (i < 3) {
          expect((c.state as CaptureReadFailed).canAskOwner, isFalse);
          await c.rescan();
          await pumpEventQueue();
        }
      }
      expect(c.state, const CaptureReadFailed(attempts: 3, canAskOwner: true));
      await c.close();
    },
  );

  test(
    'Rescan from Locked deletes the evidence file and scans again',
    () async {
      final f = evidenceFile(tmp, 'b');
      final c = cubit();
      await c.start(testPreview);
      reader.controller!.add(lockedProgress(f));
      await pumpEventQueue();
      expect(f.existsSync(), isTrue);
      await c.rescan();
      await pumpEventQueue();
      expect(f.existsSync(), isFalse);
      expect(c.state, isA<CaptureScanning>());
      expect(reader.starts, 2);
      await c.close();
    },
  );

  test('toggleTorch switches the torch while scanning', () async {
    final c = cubit();
    await c.start(testPreview);
    await c.toggleTorch();
    expect(c.state, const CaptureScanning(torchOn: true));
    verify(() => camera.setTorch(true)).called(1);
    await c.toggleTorch();
    expect(c.state, const CaptureScanning());
    verify(() => camera.setTorch(false)).called(1);
    await c.close();
  });

  test(
    'the app going inactive closes the camera; resuming reopens it',
    () async {
      final c = cubit();
      await c.start(testPreview);
      log.entries.clear();
      await c.onAppInactive();
      expect(
        log.entries,
        containsAllInOrder(['sub.cancel', 'reader.stop', 'camera.close']),
      );
      log.entries.clear();
      await c.onAppResumed();
      await pumpEventQueue();
      expect(log.entries, contains('camera.open'));
      expect(c.state, isA<CaptureScanning>());
      expect(reader.starts, 2);
      await c.close();
    },
  );

  test('a locked step is not restarted when the app resumes', () async {
    final f = evidenceFile(tmp, 'c');
    final c = cubit();
    await c.start(testPreview);
    reader.controller!.add(lockedProgress(f));
    await pumpEventQueue();
    await c.onAppInactive();
    await c.onAppResumed();
    expect(c.state, isA<CaptureLocked<DashboardReading>>());
    expect(reader.starts, 1);
    await c.close();
  });

  test('a reader error is ocrUnavailable', () async {
    final c = cubit();
    await c.start(testPreview);
    reader.controller!.addError(StateError('three in a row'));
    await pumpEventQueue();
    expect(c.state, const CaptureError(FuelErrorCode.ocrUnavailable));
    await c.close();
  });

  test('close() runs the steps in order and deletes unsent evidence', () async {
    final f = evidenceFile(tmp, 'd');
    final c = cubit();
    await c.start(testPreview);
    reader.controller!.add(lockedProgress(f));
    await pumpEventQueue();
    log.entries.clear();
    await c.close();
    expect(
      log.entries,
      containsAllInOrder(['sub.cancel', 'reader.stop', 'camera.close']),
    );
    expect(f.existsSync(), isFalse);
  });

  // R-6: the tank level is picked at step 1, before fueling (API.md §9.2).
  test(
    'pickGauge works at step 1; at step 3 only with no level kept',
    () async {
      final before = cubit();
      expect(before.needsGauge, isTrue);
      await before.start(testPreview);
      reader.controller!.add(lockedProgress(evidenceFile(tmp, 'e')));
      await pumpEventQueue();
      before.pickGauge(GaugePosition.half);
      expect(
        (before.state as CaptureLocked<DashboardReading>).gauge,
        GaugePosition.half,
      );
      await before.close();

      // Step 3 on a phone that has no level from step 1 asks for it.
      final after = cubit(mode: DashboardCaptureMode.after);
      await after.start(testPreview);
      expect(after.needsGauge, isTrue);
      reader.controller!.add(lockedProgress(evidenceFile(tmp, 'f')));
      await pumpEventQueue();
      after.pickGauge(GaugePosition.half);
      expect(
        (after.state as CaptureLocked<DashboardReading>).gauge,
        GaugePosition.half,
      );
      await after.close();
    },
  );

  group('submit', () {
    FuelSession sess(SessionStatus st, {DashboardReading? before}) =>
        FuelSession(
          id: 'sess',
          carId: 'c1',
          driverId: 'd1',
          stationId: 'st1',
          status: st,
          readings: SessionReadings(before: before),
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        );

    Car car60({int lifetimeKm = 0}) => Car(
      id: 'c1',
      ownerId: 'd1',
      relation: CarRelation.owner,
      brand: 'T',
      model: 'C',
      licensePlate: 'ABC1',
      vehicleCategory: VehicleCategory.sedan,
      fuelType: FuelType.gasoline95,
      tankCapacityMl: 60000,
      lifetimeKm: lifetimeKm,
      hasTag: true,
      updatedAt: DateTime(2026),
    );

    Future<DashboardCaptureCubit> lockedCubit(
      DashboardCaptureMode mode, {
      required File photo,
      DashboardReading? before,
      DashboardReading reading = dashboardReading,
      int? levelBefore,
      int lifetimeKm = 0,
    }) async {
      when(repo.cachedActive).thenAnswer(
        (_) async => StartedSession(
          session: sess(SessionStatus.pumpDone, before: before),
          car: car60(lifetimeKm: lifetimeKm),
          tankLevelBeforeMl: levelBefore,
        ),
      );
      final c = cubit(mode: mode);
      await c.start(testPreview);
      reader.controller!.add(
        ScanProgress<DashboardReading>(
          fields: const {ScanField.odometer: ScanFieldState.locked},
          locked: reading,
          evidence: evidenceAt(photo.path),
        ),
      );
      await pumpEventQueue();
      return c;
    }

    test(
      'Continue → sending, the step is sent, the session host is told',
      () async {
        final f = evidenceFile(tmp, 's1');
        var told = 0;
        when(() => repo.sendDashboardBefore(any(), any(), any())).thenAnswer(
          (_) async => right(sess(SessionStatus.dashboardBeforeDone)),
        );
        final c = await lockedCubit(DashboardCaptureMode.before, photo: f)
          ..onSessionChanged = (() => told++)
          ..pickGauge(GaugePosition.quarter);
        final states = <CaptureState>[];
        c.stream.listen(states.add);
        await c.submit();
        await pumpEventQueue();
        expect(
          states.whereType<CaptureLocked<DashboardReading>>().first.submit,
          const SubmitSending(),
        );
        verify(
          () => repo.sendDashboardBefore('sess', dashboardReading, any()),
        ).called(1);
        expect(told, 1);
        await c.close();
      },
    );

    test(
      'offline → Locked with failed(offline), values and photo kept, Continue works again',
      () async {
        final f = evidenceFile(tmp, 's2');
        when(() => repo.sendDashboardBefore(any(), any(), any())).thenAnswer(
          (_) async => left(const FuelFailure(FuelErrorCode.offline)),
        );
        final c = await lockedCubit(DashboardCaptureMode.before, photo: f)
          ..pickGauge(GaugePosition.quarter);
        await c.submit();
        var s = c.state as CaptureLocked<DashboardReading>;
        expect(s.submit, const SubmitFailed(FuelErrorCode.offline));
        expect(s.reading, dashboardReading);
        expect(f.existsSync(), isTrue);
        when(() => repo.sendDashboardBefore(any(), any(), any())).thenAnswer(
          (_) async => right(sess(SessionStatus.dashboardBeforeDone)),
        );
        await c.submit();
        verify(
          () => repo.sendDashboardBefore(any(), any(), any()),
        ).called(2); // nothing queued in between
        await c.close();
      },
    );

    test('409 and 410 tell the host to reload the session', () async {
      for (final code in [
        FuelErrorCode.stepOutOfOrder,
        FuelErrorCode.sessionExpired,
      ]) {
        final f = evidenceFile(tmp, 's3${code.name}');
        when(
          () => repo.sendDashboardBefore(any(), any(), any()),
        ).thenAnswer((_) async => left(FuelFailure(code)));
        var told = 0;
        final c = await lockedCubit(DashboardCaptureMode.before, photo: f)
          ..onSessionChanged = (() => told++)
          ..pickGauge(GaugePosition.quarter);
        await c.submit();
        expect((c.state as CaptureLocked).submit, SubmitFailed(code));
        expect(told, 1, reason: '$code');
        await c.close();
      }
    });

    test('imageRejected shows the error and keeps Rescan available', () async {
      final f = evidenceFile(tmp, 's4');
      when(() => repo.sendDashboardBefore(any(), any(), any())).thenAnswer(
        (_) async => left(const FuelFailure(FuelErrorCode.imageRejected)),
      );
      final c = await lockedCubit(DashboardCaptureMode.before, photo: f)
        ..pickGauge(GaugePosition.quarter);
      await c.submit();
      expect(
        (c.state as CaptureLocked).submit,
        const SubmitFailed(FuelErrorCode.imageRejected),
      );
      await c.rescan();
      await pumpEventQueue();
      expect(c.state, isA<CaptureScanning>());
      await c.close();
    });

    test('before: Continue does nothing until a gauge is picked', () async {
      final f = evidenceFile(tmp, 's5a');
      final c = await lockedCubit(DashboardCaptureMode.before, photo: f);
      await c.submit();
      verifyNever(() => repo.sendDashboardBefore(any(), any(), any()));
      verifyNever(() => repo.saveTankLevelBefore(any(), any()));
      expect((c.state as CaptureLocked).submit, const SubmitIdle());
      await c.close();
    });

    test('before: ¼ of a 60 L tank is kept as 15,000 ml, then sent', () async {
      final f = evidenceFile(tmp, 's5b');
      when(
        () => repo.sendDashboardBefore(any(), any(), any()),
      ).thenAnswer((_) async => right(sess(SessionStatus.dashboardBeforeDone)));
      final c = await lockedCubit(DashboardCaptureMode.before, photo: f)
        ..pickGauge(GaugePosition.quarter);
      await c.submit();
      verifyInOrder([
        () => repo.saveTankLevelBefore('sess', 15000),
        () => repo.sendDashboardBefore('sess', dashboardReading, any()),
      ]);
      verifyNever(() => repo.complete(any()));
      await c.close();
    });

    test(
      'before, gauge read at 3/8: no pick, 22,500 ml kept, then sent',
      () async {
        final f = evidenceFile(tmp, 's5g');
        const read = DashboardReading(
          odometerKm: 152340,
          dteKm: 80,
          gauge: GaugeLevel(3),
        );
        when(() => repo.sendDashboardBefore(any(), any(), any())).thenAnswer(
          (_) async => right(sess(SessionStatus.dashboardBeforeDone)),
        );
        final c = await lockedCubit(
          DashboardCaptureMode.before,
          photo: f,
          reading: read,
        );
        expect(c.needsGauge, isFalse);
        c.pickGauge(GaugePosition.full); // ignored: only Rescan changes it
        expect((c.state as CaptureLocked).gauge, isNull);
        await c.submit();
        verifyInOrder([
          () => repo.saveTankLevelBefore('sess', 22500),
          () => repo.sendDashboardBefore('sess', read, any()),
        ]);
        await c.close();
      },
    );

    test('before, gauge read at full: exactly the tank, never above', () async {
      final f = evidenceFile(tmp, 's5h');
      when(
        () => repo.sendDashboardBefore(any(), any(), any()),
      ).thenAnswer((_) async => right(sess(SessionStatus.dashboardBeforeDone)));
      final c = await lockedCubit(
        DashboardCaptureMode.before,
        photo: f,
        reading: const DashboardReading(
          odometerKm: 152340,
          gauge: GaugeLevel(8),
        ),
      );
      await c.submit();
      verify(() => repo.saveTankLevelBefore('sess', 60000)).called(1);
      await c.close();
    });

    test(
      'after: the level from step 1 goes out with no gauge to pick',
      () async {
        final f = evidenceFile(tmp, 's5c');
        when(
          () => repo.sendDashboardAfter(any(), any(), any(), any()),
        ).thenAnswer(
          (_) async => right(sess(SessionStatus.dashboardAfterDone)),
        );
        when(
          () => repo.complete(any()),
        ).thenAnswer((_) async => right(sess(SessionStatus.accepted)));
        final c = await lockedCubit(
          DashboardCaptureMode.after,
          photo: f,
          levelBefore: 15000,
        );
        expect(c.needsGauge, isFalse);
        c.pickGauge(GaugePosition.full); // ignored: the level is known
        expect((c.state as CaptureLocked).gauge, isNull);
        await c.submit();
        verifyInOrder([
          () => repo.sendDashboardAfter('sess', dashboardReading, 15000, any()),
          () => repo.complete('sess'),
        ]);
        await c.close();
      },
    );

    test('after with no level kept: Continue waits for a gauge', () async {
      final f = evidenceFile(tmp, 's5');
      final c = await lockedCubit(DashboardCaptureMode.after, photo: f);
      await c.submit();
      verifyNever(() => repo.sendDashboardAfter(any(), any(), any(), any()));
      expect((c.state as CaptureLocked).submit, const SubmitIdle());
      await c.close();
    });

    test(
      'after with no level kept: ¾ of a 60 L tank is sent as 45,000 ml, then complete',
      () async {
        final f = evidenceFile(tmp, 's6');
        when(
          () => repo.sendDashboardAfter(any(), any(), any(), any()),
        ).thenAnswer(
          (_) async => right(sess(SessionStatus.dashboardAfterDone)),
        );
        when(
          () => repo.complete(any()),
        ).thenAnswer((_) async => right(sess(SessionStatus.accepted)));
        final c = await lockedCubit(DashboardCaptureMode.after, photo: f);
        c.pickGauge(GaugePosition.threeQuarters);
        await c.submit();
        verifyInOrder([
          () => repo.sendDashboardAfter('sess', dashboardReading, 45000, any()),
          () => repo.complete('sess'),
        ]);
        await c.close();
      },
    );

    test('after: if complete fails, Finish calls complete only', () async {
      final f = evidenceFile(tmp, 's7');
      when(
        () => repo.sendDashboardAfter(any(), any(), any(), any()),
      ).thenAnswer((_) async => right(sess(SessionStatus.dashboardAfterDone)));
      when(
        () => repo.complete(any()),
      ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
      final c = await lockedCubit(DashboardCaptureMode.after, photo: f);
      c.pickGauge(GaugePosition.half);
      await c.submit();
      var s = c.state as CaptureLocked<DashboardReading>;
      expect(s.stepSent, isTrue);
      expect(s.submit, const SubmitFailed(FuelErrorCode.offline));
      when(
        () => repo.complete(any()),
      ).thenAnswer((_) async => right(sess(SessionStatus.accepted)));
      await c.submit(); // Finish
      verify(
        () => repo.sendDashboardAfter(any(), any(), any(), any()),
      ).called(1);
      verify(() => repo.complete('sess')).called(2);
      await c.close();
    });

    test(
      'after: the odometer-drop warning shows when after < before (FR-046)',
      () async {
        final f = evidenceFile(tmp, 's8');
        final c = await lockedCubit(
          DashboardCaptureMode.after,
          photo: f,
          before: const DashboardReading(odometerKm: 200000),
          reading: const DashboardReading(odometerKm: 152340),
        );
        expect((c.state as CaptureLocked).warnings, {PumpWarning.odometerDrop});
        await c.close();
      },
    );

    test('the below-registered warning shows when the reading is under the '
        "car's km, in both steps (FR-049)", () async {
      for (final mode in DashboardCaptureMode.values) {
        final c = await lockedCubit(
          mode,
          photo: evidenceFile(tmp, 's10-${mode.name}'),
          reading: const DashboardReading(odometerKm: 482),
          lifetimeKm: 48000,
        );
        expect((c.state as CaptureLocked).warnings, {
          PumpWarning.odometerBelowRegistered,
        });
        await c.close();
      }
    });

    test('no below-registered warning when the reading is at or above the '
        "car's km, or the km are not registered", () async {
      var c = await lockedCubit(
        DashboardCaptureMode.before,
        photo: evidenceFile(tmp, 's11'),
        reading: const DashboardReading(odometerKm: 48215),
        lifetimeKm: 48000,
      );
      expect((c.state as CaptureLocked).warnings, isEmpty);
      await c.close();
      c = await lockedCubit(
        DashboardCaptureMode.before,
        photo: evidenceFile(tmp, 's11b'),
        reading: const DashboardReading(odometerKm: 482),
      );
      expect((c.state as CaptureLocked).warnings, isEmpty);
      await c.close();
    });

    test(
      'after: no warning when the odometer went up or "before" is missing',
      () async {
        final f = evidenceFile(tmp, 's9');
        var c = await lockedCubit(
          DashboardCaptureMode.after,
          photo: f,
          before: const DashboardReading(odometerKm: 100),
        );
        expect((c.state as CaptureLocked).warnings, isEmpty);
        await c.close();
        c = await lockedCubit(
          DashboardCaptureMode.after,
          photo: evidenceFile(tmp, 's9b'),
        );
        expect((c.state as CaptureLocked).warnings, isEmpty);
        await c.close();
      },
    );
  });

  group('zoom (PU-024, R37)', () {
    Future<DashboardCaptureCubit> scanningCubit() async {
      final c = cubit();
      await c.start(testPreview);
      await pumpEventQueue();
      return c;
    }

    test(
      'toggleZoom goes to 2× and back; close() puts the camera at 1×',
      () async {
        final c = await scanningCubit();
        await c.toggleZoom();
        expect((c.state as CaptureScanning).zoomed, isTrue);
        verify(() => camera.setZoom(2.0)).called(1);
        await c.toggleZoom();
        expect((c.state as CaptureScanning).zoomed, isFalse);
        verify(() => camera.setZoom(1.0)).called(1);
        await c.toggleZoom();
        verify(() => camera.setZoom(2.0)).called(1);
        await c.close();
        verify(() => camera.setZoom(1.0)).called(1);
      },
    );

    test('a camera with less than 2× zooms to its maximum', () async {
      when(camera.maxZoom).thenAnswer((_) async => 1.5);
      final c = await scanningCubit();
      await c.toggleZoom();
      verify(() => camera.setZoom(1.5)).called(1);
      expect((c.state as CaptureScanning).zoomed, isTrue);
      await c.close();
    });

    test('a camera error keeps the zoom as it was', () async {
      when(() => camera.setZoom(any())).thenThrow(StateError('no zoom'));
      final c = await scanningCubit();
      await c.toggleZoom();
      expect((c.state as CaptureScanning).zoomed, isFalse);
      await c.close();
    });

    test('the torch keeps the zoom', () async {
      final c = await scanningCubit();
      await c.toggleZoom();
      await c.toggleTorch();
      final s = c.state as CaptureScanning;
      expect((s.torchOn, s.zoomed), (true, true));
      await c.close();
    });
  });

  group('the Ciro code on step 1 (PU-032, R38)', () {
    StartedSession withStartId(String? id) => StartedSession(
      session: FuelSession(
        id: 'sess',
        carId: 'c1',
        driverId: 'd1',
        stationId: 'st1',
        status: SessionStatus.tagScanned,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      ),
      startId: id,
    );

    Future<CaptureLocked<DashboardReading>> lockWith(
      String? qr, {
      String? startId = '04A2B1',
      DashboardCaptureMode mode = DashboardCaptureMode.before,
    }) async {
      repo = mockSessionRepo(cached: withStartId(startId));
      final c = cubit(mode: mode);
      addTearDown(c.close);
      await c.start(testPreview);
      await pumpEventQueue();
      reader.controller!.add(
        ScanProgress<DashboardReading>(
          fields: const {ScanField.odometer: ScanFieldState.locked},
          locked: DashboardReading(odometerKm: 1, qrValue: qr),
          evidence: evidenceAt(evidenceFile(tmp, 'q').path),
        ),
      );
      await pumpEventQueue();
      return c.state as CaptureLocked<DashboardReading>;
    }

    test("the start car's code → matches", () async {
      final locked = await lockWith('ciro-fuel:car:04a2b1');
      expect(locked.reading.ciroCodeMatches, isTrue);
      expect(locked.reading.ciroCodeRead, isTrue);
    });

    test("another car's code → does not match", () async {
      final locked = await lockWith('ciro-fuel:car:04a2b2');
      expect(locked.reading.ciroCodeMatches, isFalse);
    });

    test('no code, or no start id after a restart → unknown', () async {
      expect((await lockWith(null)).reading.ciroCodeMatches, isNull);
      expect(
        (await lockWith(
          'ciro-fuel:car:04a2b1',
          startId: null,
        )).reading.ciroCodeMatches,
        isNull,
      );
    });

    test('step 3 never checks a code', () async {
      final locked = await lockWith(
        'ciro-fuel:car:04a2b1',
        mode: DashboardCaptureMode.after,
      );
      expect(locked.reading.ciroCodeMatches, isNull);
    });
  });
}
