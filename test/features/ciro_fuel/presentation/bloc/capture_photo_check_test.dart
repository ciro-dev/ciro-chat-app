import 'dart:io';

import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_session.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/owner_review.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/scan_progress.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/capture_state.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/dashboard_capture_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/pump_capture_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

import 'capture_test_helpers.dart';

/// Real file deletes finish outside the event queue: waits for [done].
Future<void> settleUntil(bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// The photo check on the capture steps (FR-090 to FR-092, R47).
void main() {
  late CallLog log;
  late MockScanCamera camera;
  late MockFeedback feedback;
  late Directory tmp;

  setUpAll(registerCaptureFallbacks);

  setUp(() {
    log = CallLog();
    camera = mockCamera(log);
    feedback = mockFeedback();
    tmp = Directory.systemTemp.createTempSync('photo_check_cubit');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  FuelSession session({
    String owner = 'owner',
    OwnerReview? review,
    SessionStatus status = SessionStatus.tagScanned,
  }) => FuelSession(
    id: 'sess',
    carId: 'c1',
    driverId: 'driver',
    stationId: 'st1',
    status: status,
    carOwnerIdSnapshot: owner,
    carTankCapacityMlSnapshot: 60000,
    ownerReview: review,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );

  final marked = OwnerReview(
    requestedAt: DateTime(2026),
    reason: 'ciro:photo-suspected:dashboard-before',
  );

  const suspectedReading = DashboardReading(
    odometerKm: 152340,
    dteKm: 80,
    photoSuspected: true,
  );

  group('dashboard step 1', () {
    late FakeDashboardReader reader;
    late MockSessionRepo repo;

    MockSessionRepo repoFor(FuelSession s) {
      final r = mockSessionRepo(cached: StartedSession(session: s));
      when(
        () => r.sendDashboardBefore(any(), any(), any()),
      ).thenAnswer((_) async => right(s));
      when(
        () => r.requestOwnerReview(any(), any()),
      ).thenAnswer((_) async => right(s));
      return r;
    }

    Future<DashboardCaptureCubit> started(FuelSession s) async {
      reader = FakeDashboardReader(log);
      repo = repoFor(s);
      final c = DashboardCaptureCubit(
        camera,
        reader,
        feedback,
        repo,
        DashboardCaptureMode.before,
        'sess',
      );
      await c.start(testPreview);
      await pumpEventQueue();
      return c;
    }

    Future<File> lock(
      DashboardCaptureCubit c, {
      DashboardReading reading = suspectedReading,
      String name = 'p',
    }) async {
      final before = reader.starts;
      final f = evidenceFile(tmp, '$name$before');
      reader.controller!.add(
        ScanProgress<DashboardReading>(
          fields: const {ScanField.odometer: ScanFieldState.locked},
          locked: reading,
          evidence: evidenceAt(f.path),
        ),
      );
      await pumpEventQueue();
      // A suspected photo restarts the reader and deletes the file.
      await settleUntil(
        () =>
            c.state is CaptureLocked ||
            (reader.starts > before && !f.existsSync()),
      );
      return f;
    }

    test('suspected locks 1–3 are thrown away and the camera reads again, '
        'with the message', () async {
      final c = await started(session());
      for (var i = 1; i <= 3; i++) {
        final f = await lock(c);
        expect(c.state, isA<CaptureScanning>());
        expect((c.state as CaptureScanning).suspectedAttempt, i);
        expect(f.existsSync(), isFalse, reason: 'photo $i deleted');
        expect(reader.starts, i + 1);
      }
      expect(c.suspectedLocks, 3);
      // The camera stays open between tries.
      expect(log.entries.where((e) => e == 'camera.close'), isEmpty);
      verifyNever(feedback.lock);
      await c.close();
    });

    test('the 4th locks with the photo kept and the review pending', () async {
      final c = await started(session());
      for (var i = 0; i < 3; i++) {
        await lock(c);
      }
      final f = await lock(c);
      final s = c.state as CaptureLocked<DashboardReading>;
      expect(s.reading.photoSuspected, isTrue);
      expect(s.review, ReviewMark.pending);
      expect(s.evidence.filePath, f.path);
      expect(f.existsSync(), isTrue);
      verify(feedback.lock).called(1);
      await c.close();
    });

    test('Continue marks the session first, then sends the step', () async {
      final c = await started(session());
      for (var i = 0; i < 4; i++) {
        await lock(c);
      }
      c.pickGauge(GaugePosition.half);
      await c.submit();
      verifyInOrder([
        () => repo.requestOwnerReview('sess', CaptureStep.dashboardBefore),
        () => repo.sendDashboardBefore('sess', any(), any()),
      ]);
      expect(
        (c.state as CaptureLocked<DashboardReading>).review,
        ReviewMark.marked,
      );
      await c.close();
    });

    test('a failed mark sends nothing and lets the driver try again '
        '(FR-006)', () async {
      final c = await started(session());
      for (var i = 0; i < 4; i++) {
        await lock(c);
      }
      when(
        () => repo.requestOwnerReview(any(), any()),
      ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
      c.pickGauge(GaugePosition.half);
      await c.submit();
      var s = c.state as CaptureLocked<DashboardReading>;
      expect(s.submit, const SubmitFailed(FuelErrorCode.offline));
      expect(s.review, ReviewMark.pending);
      verifyNever(() => repo.sendDashboardBefore(any(), any(), any()));

      when(
        () => repo.requestOwnerReview(any(), any()),
      ).thenAnswer((_) async => right(session(review: marked)));
      await c.submit();
      verify(() => repo.requestOwnerReview(any(), any())).called(2);
      verify(() => repo.sendDashboardBefore(any(), any(), any())).called(1);
      s = c.state as CaptureLocked<DashboardReading>;
      expect(s.review, ReviewMark.marked);
      await c.close();
    });

    test('marked but the step failed: Continue sends again without marking '
        'again', () async {
      final c = await started(session());
      for (var i = 0; i < 4; i++) {
        await lock(c);
      }
      when(
        () => repo.sendDashboardBefore(any(), any(), any()),
      ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
      c.pickGauge(GaugePosition.half);
      await c.submit();
      expect(
        (c.state as CaptureLocked<DashboardReading>).review,
        ReviewMark.marked,
      );
      await c.submit();
      verify(() => repo.requestOwnerReview(any(), any())).called(1);
      verify(() => repo.sendDashboardBefore(any(), any(), any())).called(2);
      await c.close();
    });

    test(
      'a session already marked accepts a suspected photo at once',
      () async {
        final c = await started(session(review: marked));
        await lock(c);
        final s = c.state as CaptureLocked<DashboardReading>;
        expect(s.reading.photoSuspected, isTrue);
        expect(s.review, ReviewMark.marked);
        c.pickGauge(GaugePosition.half);
        await c.submit();
        verifyNever(() => repo.requestOwnerReview(any(), any()));
        verify(() => repo.sendDashboardBefore(any(), any(), any())).called(1);
        await c.close();
      },
    );

    test("the owner's own car: the 4th is accepted with no review", () async {
      final c = await started(session(owner: 'driver'));
      for (var i = 0; i < 3; i++) {
        await lock(c);
        expect(c.state, isA<CaptureScanning>());
      }
      await lock(c);
      final s = c.state as CaptureLocked<DashboardReading>;
      expect(s.reading.photoSuspected, isTrue);
      expect(s.review, ReviewMark.none);
      c.pickGauge(GaugePosition.half);
      await c.submit();
      verifyNever(() => repo.requestOwnerReview(any(), any()));
      await c.close();
    });

    test('a clean lock is accepted at once and clears the message', () async {
      final c = await started(session());
      await lock(c);
      expect((c.state as CaptureScanning).suspectedAttempt, 1);
      await lock(c, reading: dashboardReading);
      final s = c.state as CaptureLocked<DashboardReading>;
      expect(s.review, ReviewMark.none);
      expect(s.reading.photoSuspected, isFalse);
      await c.rescan();
      await pumpEventQueue();
      expect((c.state as CaptureScanning).suspectedAttempt, 0);
      // The count stays with the step: one more try was used.
      expect(c.suspectedLocks, 1);
      await c.close();
    });

    test('suspected photos are counted apart from failed attempts '
        '(FR-026)', () async {
      final c = await started(session());
      c.readTimeout = const Duration(milliseconds: 20);
      await lock(c);
      expect(c.attempts, 0);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(c.state, isA<CaptureReadFailed>());
      expect((c.state as CaptureReadFailed).attempts, 1);
      expect(c.suspectedLocks, 1);
      await c.close();
    });

    test('a new step starts its own count', () async {
      final c = await started(session());
      await lock(c);
      await lock(c);
      await c.close();
      final next = await started(session());
      expect(next.suspectedLocks, 0);
      await lock(next);
      expect((next.state as CaptureScanning).suspectedAttempt, 1);
      await next.close();
    });
  });

  group('pump step', () {
    late FakePumpReader reader;
    late MockSessionRepo repo;

    const suspectedPump = PumpReading(
      litersMl: 44720,
      litersDecimals: 2,
      unitPriceMilli: 2330,
      totalHalalas: 10420,
      photoSuspected: true,
    );

    Future<PumpCaptureCubit> started(FuelSession s) async {
      reader = FakePumpReader(log);
      repo = mockSessionRepo(cached: StartedSession(session: s));
      when(
        () => repo.sendPumpReading(any(), any(), any(), any()),
      ).thenAnswer((_) async => right(s));
      when(
        () => repo.requestOwnerReview(any(), any()),
      ).thenAnswer((_) async => right(s));
      final c = PumpCaptureCubit(
        camera,
        reader,
        feedback,
        repo,
        mockStationsRepo(),
        'sess',
        FuelType.gasoline95,
      );
      await c.start(testPreview);
      await pumpEventQueue();
      return c;
    }

    Future<void> lock(PumpCaptureCubit c) async {
      final before = reader.starts;
      reader.controller!.add(
        ScanProgress<PumpReading>(
          fields: const {ScanField.liters: ScanFieldState.locked},
          locked: suspectedPump,
          evidence: evidenceAt(evidenceFile(tmp, 'pump$before').path),
        ),
      );
      await pumpEventQueue();
      await settleUntil(
        () => c.state is CaptureLocked || reader.starts > before,
      );
    }

    test('3 tries, then the 4th marks the session for the pump step and '
        'sends', () async {
      final c = await started(
        session(status: SessionStatus.dashboardBeforeDone),
      );
      for (var i = 1; i <= 3; i++) {
        await lock(c);
        expect((c.state as CaptureScanning).suspectedAttempt, i);
      }
      await lock(c);
      expect(
        (c.state as CaptureLocked<PumpReading>).review,
        ReviewMark.pending,
      );
      await c.submit();
      verifyInOrder([
        () => repo.requestOwnerReview('sess', CaptureStep.pump),
        () => repo.sendPumpReading('sess', any(), FuelType.gasoline95, any()),
      ]);
      await c.close();
    });

    test(
      'marked at step 1: a suspected pump photo is accepted at once',
      () async {
        final c = await started(
          session(status: SessionStatus.dashboardBeforeDone, review: marked),
        );
        await lock(c);
        expect(
          (c.state as CaptureLocked<PumpReading>).review,
          ReviewMark.marked,
        );
        await c.submit();
        verifyNever(() => repo.requestOwnerReview(any(), any()));
        await c.close();
      },
    );
  });
}
