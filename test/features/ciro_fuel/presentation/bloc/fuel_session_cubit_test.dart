import 'dart:async';

import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_session.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/fuel_session_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_session_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements FuelSessionRepository {}

void main() {
  late _Repo repo;
  late StreamController<StartedSession?> stream;

  FuelSession session(SessionStatus status, {DateTime? updated}) => FuelSession(
    id: 'v1',
    carId: 'c1',
    driverId: 'd1',
    stationId: 'st1',
    status: status,
    createdAt: DateTime.utc(2026, 5, 1, 8),
    updatedAt: updated ?? DateTime.utc(2026, 5, 1, 8, 5),
  );

  StartedSession started(SessionStatus s, {DateTime? updated}) =>
      StartedSession(session: session(s, updated: updated));

  setUp(() {
    repo = _Repo();
    stream = StreamController<StartedSession?>.broadcast();
    when(() => repo.watchSession('v1')).thenAnswer((_) => stream.stream);
    when(
      () => repo.refreshSession('v1'),
    ).thenAnswer((_) async => right(session(SessionStatus.tagScanned)));
    when(() => repo.releaseSession('v1')).thenAnswer((_) async {});
  });
  tearDown(() => stream.close());

  Future<FuelSessionCubit> open() async {
    final c = FuelSessionCubit(repo);
    await c.open('v1');
    return c;
  }

  test('it follows watchSession and calls refreshSession on open', () async {
    final c = await open();
    verify(() => repo.watchSession('v1')).called(1);
    verify(() => repo.refreshSession('v1')).called(1);
    stream.add(started(SessionStatus.tagScanned));
    await pumpEventQueue();
    expect(c.state.phase, SessionPhase.dashboardBefore);
    await c.close();
  });

  test(
    'an API result alone never changes the state (constitution III)',
    () async {
      when(
        () => repo.refreshSession('v1'),
      ).thenAnswer((_) async => right(session(SessionStatus.accepted)));
      final c = await open();
      expect(c.state.phase, SessionPhase.loading);
      await c.close();
    },
  );

  group('each status maps to its step', () {
    final cases = {
      SessionStatus.tagScanned: SessionPhase.dashboardBefore,
      SessionStatus.dashboardBeforeDone: SessionPhase.fuelToAsk,
      SessionStatus.pumpDone: SessionPhase.dashboardAfter,
      SessionStatus.dashboardAfterDone: SessionPhase.finishing,
      SessionStatus.manualReviewPending: SessionPhase.result,
      SessionStatus.accepted: SessionPhase.result,
      SessionStatus.rejected: SessionPhase.result,
      SessionStatus.expired: SessionPhase.expired,
      SessionStatus.canceled: SessionPhase.expired,
    };
    for (final e in cases.entries) {
      test('${e.key.name} → ${e.value.name}', () async {
        final c = await open();
        stream.add(started(e.key));
        await pumpEventQueue();
        expect(c.state.phase, e.value);
        await c.close();
      });
    }
  });

  test('fuel to ask, then Continue opens the pump camera', () async {
    final c = await open();
    stream.add(started(SessionStatus.dashboardBeforeDone));
    await pumpEventQueue();
    expect(c.state.phase, SessionPhase.fuelToAsk);
    c.continueToPump();
    expect(c.state.phase, SessionPhase.pump);
    await c.close();
  });

  test('it resumes from the cache first, then the refresh', () async {
    final c = FuelSessionCubit(repo);
    final seen = <SessionPhase>[];
    c.stream.listen((s) => seen.add(s.phase));
    when(() => repo.watchSession('v1')).thenAnswer((_) async* {
      yield started(SessionStatus.pumpDone);
    });
    await c.open('v1');
    await pumpEventQueue();
    expect(seen.first, SessionPhase.dashboardAfter);
    verify(() => repo.refreshSession('v1')).called(1);
    await c.close();
  });

  test('404 → gone (home)', () async {
    when(
      () => repo.refreshSession('v1'),
    ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.notFound)));
    final c = await open();
    expect(c.state.phase, SessionPhase.gone);
    await c.close();
  });

  test('410 → expired', () async {
    when(() => repo.refreshSession('v1')).thenAnswer(
      (_) async => left(const FuelFailure(FuelErrorCode.sessionExpired)),
    );
    final c = await open();
    expect(c.state.phase, SessionPhase.expired);
    await c.close();
  });

  test('offline on resume shows the cached step, marked offline', () async {
    when(
      () => repo.refreshSession('v1'),
    ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
    final c = FuelSessionCubit(repo);
    await c.open('v1');
    // The cache read can land after the failed refresh: it still wins.
    stream.add(started(SessionStatus.pumpDone));
    await pumpEventQueue();
    expect(c.state.phase, SessionPhase.dashboardAfter);
    expect(c.state.offline, isTrue);
    await c.close();
  });

  test('offline with nothing cached → unavailable', () async {
    when(
      () => repo.refreshSession('v1'),
    ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
    final c = await open();
    expect(c.state.phase, SessionPhase.unavailable);
    await c.close();
  });

  test('reload after coming back online clears the offline mark', () async {
    when(
      () => repo.refreshSession('v1'),
    ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
    final c = await open();
    stream.add(started(SessionStatus.tagScanned));
    await pumpEventQueue();
    expect(c.state.offline, isTrue);
    when(
      () => repo.refreshSession('v1'),
    ).thenAnswer((_) async => right(session(SessionStatus.tagScanned)));
    await c.reload();
    expect(c.state.offline, isFalse);
    await c.close();
  });

  test('reload (the answer to stepOutOfOrder) asks the server again', () async {
    final c = await open();
    await c.reload();
    verify(() => repo.refreshSession('v1')).called(2);
    await c.close();
  });

  test('the advisory countdown is updatedAt + 30 min − now', () async {
    final c = await open();
    stream.add(
      started(
        SessionStatus.tagScanned,
        updated: DateTime.utc(2026, 5, 1, 8, 0),
      ),
    );
    await pumpEventQueue();
    expect(c.state.expiresAt, DateTime.utc(2026, 5, 1, 8, 30));
    expect(
      c.state.timeLeft(DateTime.utc(2026, 5, 1, 8, 10)),
      const Duration(minutes: 20),
    );
    expect(c.state.timeLeft(DateTime.utc(2026, 5, 1, 9)), Duration.zero);
    await c.close();
  });

  test('the finished steps are listed', () async {
    final c = await open();
    stream.add(started(SessionStatus.pumpDone));
    await pumpEventQueue();
    expect(c.state.doneSteps, {CaptureStep.dashboardBefore, CaptureStep.pump});
    await c.close();
  });

  test('release forgets the session on the phone', () async {
    final c = await open();
    await c.release();
    verify(() => repo.releaseSession('v1')).called(1);
    await c.close();
  });

  group('cancel (local, no server route)', () {
    test('success → gone, so the page returns to Fuel home', () async {
      when(
        () => repo.cancel('v1'),
      ).thenAnswer((_) async => right(session(SessionStatus.canceled)));
      final c = await open();
      stream.add(started(SessionStatus.pumpDone));
      await pumpEventQueue();
      expect(await c.cancel(), isTrue);
      expect(c.state.phase, SessionPhase.gone);
      expect(c.state.canceling, isFalse);
      await c.close();
    });

    test('failure → false, the step stays and the error shows', () async {
      when(() => repo.cancel('v1')).thenAnswer(
        (_) async => left(const FuelFailure(FuelErrorCode.notFound)),
      );
      final c = await open();
      stream.add(started(SessionStatus.pumpDone));
      await pumpEventQueue();
      expect(await c.cancel(), isFalse);
      expect(c.state.phase, SessionPhase.dashboardAfter);
      expect(c.state.error, FuelErrorCode.notFound);
      expect(c.state.canceling, isFalse);
      await c.close();
    });

    test('a second tap while it is in flight does nothing', () async {
      final gate = Completer<void>();
      when(() => repo.cancel('v1')).thenAnswer((_) async {
        await gate.future;
        return right(session(SessionStatus.canceled));
      });
      final c = await open();
      final first = c.cancel();
      expect(c.state.canceling, isTrue);
      expect(await c.cancel(), isFalse);
      gate.complete();
      expect(await first, isTrue);
      verify(() => repo.cancel('v1')).called(1);
      await c.close();
    });

    test(
      'a canceled session read back from the server is the expired view',
      () async {
        final c = await open();
        stream.add(started(SessionStatus.canceled));
        await pumpEventQueue();
        expect(c.state.phase, SessionPhase.expired);
        await c.close();
      },
    );
  });
}
