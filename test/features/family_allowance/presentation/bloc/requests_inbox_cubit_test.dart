import 'dart:async';

import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/core/services/biometric_gate_service.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/allowance_request_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/child_summary_model.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/allowance_request.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/child_summary.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/request_outcome.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/repositories/allowance_requests_repository.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/requests_inbox_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class MockRequests extends Mock implements AllowanceRequestsRepository {}

class MockGate extends Mock implements BiometricGateService {}

AllowanceRequestModel request({
  String id = 'r1',
  RequestStatus status = RequestStatus.pending,
  int halalas = 5000,
  String? note,
  int? approved,
}) => AllowanceRequestModel(
  id: id,
  childId: 'c1',
  childName: 'Sara',
  amount: Money(halalas),
  reason: RequestReason.food,
  source: RequestSource.watch,
  status: status,
  approvedAmount: approved == null ? null : Money(approved),
  parentNote: note,
  createdAt: DateTime.utc(2026, 11, 18, 9),
  expiresAt: DateTime.utc(2026, 11, 19, 9),
);

ChildSummaryModel summary() => ChildSummaryModel(
  childId: 'c1',
  childName: 'Sara',
  rev: 4,
  balance: const Money(5000),
  spentToday: Money.zero,
  effectiveDailyLimit: const Money(9000),
  availableToday: const Money(5000),
  spentThisMonth: Money.zero,
  allowancePaidThisMonth: Money.zero,
  leftThisMonth: Money.zero,
  cardStatus: CardStatus.active,
  limits: AllowanceLimits.empty,
  updatedAt: DateTime.utc(2026, 11, 18),
);

void main() {
  setUpAll(() {
    registerFallbackValue(Money.zero);
  });

  late MockRequests requests;
  late MockGate gate;
  late StreamController<List<AllowanceRequest>> pending;
  late RequestsInboxCubit cubit;

  setUp(() {
    requests = MockRequests();
    gate = MockGate();
    pending = StreamController<List<AllowanceRequest>>.broadcast();
    when(
      () => requests.watchPendingRequests(),
    ).thenAnswer((_) => pending.stream);
    when(
      () => requests.refreshForParent(pending: true),
    ).thenAnswer((_) async => const Right(RequestPage(items: [])));
    when(
      () => requests.refreshForParent(pending: false),
    ).thenAnswer((_) async => const Right(RequestPage(items: [])));
    when(() => requests.getCachedRequest(any())).thenAnswer((_) async => null);
    when(
      () => gate.confirm(any()),
    ).thenAnswer((_) async => BiometricResult.passed);
    cubit = RequestsInboxCubit(requests, gate);
  });

  tearDown(() async {
    await cubit.close();
    await pending.close();
  });

  test(
    'start follows the pending cache and loads pending and answered lists',
    () async {
      when(() => requests.refreshForParent(pending: false)).thenAnswer(
        (_) async => Right(
          RequestPage(
            items: [request(id: 'old', status: RequestStatus.declined)],
          ),
        ),
      );
      cubit.start();
      pending.add([request()]);
      await pumpEventQueue();
      expect(cubit.state.pending.single.id, 'r1');
      expect(cubit.state.resolved.single.id, 'old');
      expect(cubit.state.loading, isFalse);
    },
  );

  group('approve', () {
    Future<void> approve(int halalas, {String? note}) =>
        cubit.approve(request(), Money(halalas), note: note, reason: 'Confirm');

    test(
      'in full: unlock first, then the request amount, then the sheet shows the answer',
      () async {
        final done = request(status: RequestStatus.approved, approved: 5000);
        when(
          () => requests.approve('r1', const Money(5000), note: null),
        ).thenAnswer(
          (_) async => Right(ApproveResult(request: done, summary: summary())),
        );

        await approve(5000);

        verifyInOrder([
          () => gate.confirm('Confirm'),
          () => requests.approve('r1', const Money(5000), note: null),
        ]);
        expect(cubit.state.actionStatus, RequestActionStatus.success);
        expect(cubit.state.action, RequestAction.approve);
        expect(cubit.state.selected!.status, RequestStatus.approved);
      },
    );

    test(
      'in part (0 < x < requested) with a note; the note is trimmed',
      () async {
        final done = request(
          status: RequestStatus.partiallyApproved,
          approved: 2000,
          note: 'Use it for lunch',
        );
        when(
          () => requests.approve(
            'r1',
            const Money(2000),
            note: 'Use it for lunch',
          ),
        ).thenAnswer(
          (_) async => Right(ApproveResult(request: done, summary: summary())),
        );
        await approve(2000, note: '  Use it for lunch  ');
        expect(cubit.state.selected!.status, RequestStatus.partiallyApproved);
        expect(cubit.state.selected!.parentNote, 'Use it for lunch');
      },
    );

    test(
      'a note longer than 140 characters is cut to 140; an empty note is not sent',
      () async {
        when(
          () => requests.approve(any(), any(), note: any(named: 'note')),
        ).thenAnswer(
          (_) async =>
              Right(ApproveResult(request: request(), summary: summary())),
        );
        await approve(1000, note: 'x' * 200);
        expect(
          verify(
            () => requests.approve(
              'r1',
              const Money(1000),
              note: captureAny(named: 'note'),
            ),
          ).captured.single,
          'x' * kRequestNoteMaxLength,
        );
        await approve(1000, note: '   ');
        expect(
          verify(
            () => requests.approve(
              'r1',
              const Money(1000),
              note: captureAny(named: 'note'),
            ),
          ).captured.single,
          isNull,
        );
      },
    );

    test(
      'zero, negative and above-requested amounts are refused before any unlock or call',
      () async {
        for (final h in [0, -100, 5001]) {
          await approve(h);
          expect(cubit.state.actionStatus, RequestActionStatus.failure);
          expect(cubit.state.actionErrorCode, 'APPROVED_AMOUNT_INVALID');
        }
        verifyNever(() => gate.confirm(any()));
        verifyNever(
          () => requests.approve(any(), any(), note: any(named: 'note')),
        );
      },
    );

    test('a cancelled unlock sends nothing', () async {
      when(
        () => gate.confirm(any()),
      ).thenAnswer((_) async => BiometricResult.cancelled);
      await approve(5000);
      expect(cubit.state.actionStatus, RequestActionStatus.cancelled);
      verifyNever(
        () => requests.approve(any(), any(), note: any(named: 'note')),
      );
    });

    test('a device with no screen lock cannot approve', () async {
      when(
        () => gate.confirm(any()),
      ).thenAnswer((_) async => BiometricResult.unavailable);
      await approve(5000);
      expect(cubit.state.actionErrorCode, 'BIOMETRIC_UNAVAILABLE');
      verifyNever(
        () => requests.approve(any(), any(), note: any(named: 'note')),
      );
    });

    test(
      'INSUFFICIENT_FUNDS keeps the request pending with a message (US5-7)',
      () async {
        cubit.emit(cubit.state.copyWith(selected: request()));
        when(
          () => requests.approve(any(), any(), note: any(named: 'note')),
        ).thenAnswer(
          (_) async => Left(
            ServerFailure('x', code: 'INSUFFICIENT_FUNDS', statusCode: 409),
          ),
        );
        await approve(5000);
        expect(cubit.state.actionStatus, RequestActionStatus.failure);
        expect(cubit.state.actionErrorCode, 'INSUFFICIENT_FUNDS');
        expect(cubit.state.selected!.status, RequestStatus.pending);
      },
    );

    test(
      'REQUEST_ALREADY_RESOLVED shows the request as the server has it now (FR-056)',
      () async {
        final current = request(
          status: RequestStatus.declined,
          note: 'Not today',
        );
        when(
          () => requests.approve(any(), any(), note: any(named: 'note')),
        ).thenAnswer(
          (_) async => Left(
            ServerFailure(
              'x',
              code: 'REQUEST_ALREADY_RESOLVED',
              statusCode: 409,
              data: {'request': current.toJson()},
            ),
          ),
        );
        await approve(5000);
        expect(cubit.state.actionErrorCode, 'REQUEST_ALREADY_RESOLVED');
        expect(cubit.state.selected!.status, RequestStatus.declined);
        expect(cubit.state.selected!.parentNote, 'Not today');
      },
    );

    test('a 409 without a body falls back to the cached request', () async {
      when(() => requests.getCachedRequest('r1')).thenAnswer(
        (_) async => request(status: RequestStatus.approved, approved: 5000),
      );
      when(
        () => requests.approve(any(), any(), note: any(named: 'note')),
      ).thenAnswer(
        (_) async => Left(
          ServerFailure('x', code: 'REQUEST_ALREADY_RESOLVED', statusCode: 409),
        ),
      );
      await approve(5000);
      expect(cubit.state.selected!.status, RequestStatus.approved);
    });

    test('a double tap approves once', () async {
      final slow = Completer<Either<Failure, ApproveResult>>();
      when(
        () => requests.approve(any(), any(), note: any(named: 'note')),
      ).thenAnswer((_) => slow.future);
      final first = approve(5000);
      await pumpEventQueue();
      await approve(5000);
      slow.complete(
        Right(ApproveResult(request: request(), summary: summary())),
      );
      await first;
      verify(
        () => requests.approve(any(), any(), note: any(named: 'note')),
      ).called(1);
    });
  });

  group('decline', () {
    test('unlock, then decline with the note', () async {
      when(() => requests.decline('r1', note: 'Not today')).thenAnswer(
        (_) async =>
            Right(request(status: RequestStatus.declined, note: 'Not today')),
      );
      await cubit.decline(request(), note: 'Not today', reason: 'Confirm');
      verifyInOrder([
        () => gate.confirm('Confirm'),
        () => requests.decline('r1', note: 'Not today'),
      ]);
      expect(cubit.state.action, RequestAction.decline);
      expect(cubit.state.selected!.status, RequestStatus.declined);
    });

    test('a cancelled unlock declines nothing', () async {
      when(
        () => gate.confirm(any()),
      ).thenAnswer((_) async => BiometricResult.cancelled);
      await cubit.decline(request(), reason: 'Confirm');
      verifyNever(() => requests.decline(any(), note: any(named: 'note')));
    });

    test('declining an answered request shows the current state', () async {
      final current = request(status: RequestStatus.approved, approved: 5000);
      when(() => requests.decline(any(), note: any(named: 'note'))).thenAnswer(
        (_) async => Left(
          ServerFailure(
            'x',
            code: 'REQUEST_ALREADY_RESOLVED',
            statusCode: 409,
            data: {'request': current.toJson()},
          ),
        ),
      );
      await cubit.decline(request(), reason: 'Confirm');
      expect(cubit.state.selected!.status, RequestStatus.approved);
    });
  });

  group('open (the request sheet)', () {
    test('uses the cached request', () async {
      when(
        () => requests.getCachedRequest('r1'),
      ).thenAnswer((_) async => request());
      await cubit.open('r1');
      expect(cubit.state.selected!.id, 'r1');
      verifyNever(
        () => requests.refreshForParent(pending: any(named: 'pending')),
      );
    });

    test(
      'loads the lists when it is not cached yet (a notification tap on a cold start)',
      () async {
        var calls = 0;
        when(
          () => requests.getCachedRequest('r9'),
        ).thenAnswer((_) async => ++calls > 1 ? request(id: 'r9') : null);
        await cubit.open('r9');
        expect(cubit.state.selected!.id, 'r9');
        verify(() => requests.refreshForParent(pending: true)).called(1);
      },
    );

    test('an unknown request shows a not-found error', () async {
      await cubit.open('nope');
      expect(cubit.state.selected, isNull);
      expect(cubit.state.errorCode, 'CHILD_NOT_FOUND');
    });

    test(
      'the open sheet follows the cache when the request is answered elsewhere',
      () async {
        when(
          () => requests.getCachedRequest('r1'),
        ).thenAnswer((_) async => request());
        cubit.start();
        await cubit.open('r1');
        pending.add([request(status: RequestStatus.pending)]);
        await pumpEventQueue();
        expect(cubit.state.selected!.status, RequestStatus.pending);
      },
    );
  });

  test('acknowledgeAction returns the action to idle', () async {
    when(
      () => gate.confirm(any()),
    ).thenAnswer((_) async => BiometricResult.cancelled);
    await cubit.decline(request(), reason: 'r');
    cubit.acknowledgeAction();
    expect(cubit.state.actionStatus, RequestActionStatus.idle);
    expect(cubit.state.action, isNull);
  });
}
