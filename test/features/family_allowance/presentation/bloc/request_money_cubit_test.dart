import 'dart:async';

import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/allowance_request_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/child_summary_model.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/allowance_request.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/child_summary.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/request_outcome.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/repositories/allowance_repository.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/repositories/allowance_requests_repository.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/request_money_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class MockRequests extends Mock implements AllowanceRequestsRepository {}

class MockAllowance extends Mock implements AllowanceRepository {}

AllowanceRequestModel request({
  String id = 'r1',
  RequestStatus status = RequestStatus.pending,
  int halalas = 5000,
}) => AllowanceRequestModel(
  id: id,
  childId: 'c1',
  childName: 'Sara',
  amount: Money(halalas),
  reason: RequestReason.food,
  source: RequestSource.phone,
  status: status,
  createdAt: DateTime.utc(2026, 11, 18, 9),
  expiresAt: DateTime.utc(2026, 11, 19, 9),
);

ChildSummaryModel summary({int maxRequest = 50000, AllowanceRequest? last}) =>
    ChildSummaryModel(
      childId: 'c1',
      childName: 'Sara',
      rev: 3,
      balance: const Money(1000),
      spentToday: Money.zero,
      effectiveDailyLimit: const Money(5000),
      availableToday: const Money(1000),
      spentThisMonth: Money.zero,
      allowancePaidThisMonth: Money.zero,
      leftThisMonth: Money.zero,
      cardStatus: CardStatus.active,
      lastResolvedRequest: last,
      limits: AllowanceLimits(
        dailyLimit: const Money(5000),
        perPurchaseMax: const Money(3000),
        maxRequest: Money(maxRequest),
      ),
      updatedAt: DateTime.utc(2026, 11, 18),
    );

void main() {
  setUpAll(() {
    registerFallbackValue(Money.zero);
    registerFallbackValue(RequestReason.food);
    registerFallbackValue(RequestSource.phone);
  });

  late MockRequests requests;
  late MockAllowance allowance;
  late StreamController<List<AllowanceRequest>> mine;
  late StreamController<ChildSelf?> self;
  late RequestMoneyCubit cubit;

  setUp(() {
    requests = MockRequests();
    allowance = MockAllowance();
    mine = StreamController<List<AllowanceRequest>>.broadcast();
    self = StreamController<ChildSelf?>.broadcast();
    when(() => requests.watchMyRequests()).thenAnswer((_) => mine.stream);
    when(() => allowance.watchChildSelf()).thenAnswer((_) => self.stream);
    when(
      () => requests.refreshMine(),
    ).thenAnswer((_) async => const Right(RequestPage(items: [])));
    when(
      () => allowance.refreshMySummary(),
    ).thenAnswer((_) async => Right(summary()));
    cubit = RequestMoneyCubit(requests, allowance);
  });

  tearDown(() async {
    await cubit.close();
    await mine.close();
    await self.close();
  });

  Future<void> started() async {
    cubit.start();
    self.add(ChildSelf(childUserId: 'c1', summary: summary()));
    await pumpEventQueue();
  }

  test(
    'start loads the child’s requests and figures, and takes the limit from the summary',
    () async {
      await started();
      verify(() => requests.refreshMine()).called(1);
      verify(() => allowance.refreshMySummary()).called(1);
      expect(cubit.state.maxRequest, const Money(50000));
    },
  );

  test(
    'a request created elsewhere (the watch) shows up as pending here',
    () async {
      await started();
      mine.add([request()]);
      await pumpEventQueue();
      expect(cubit.state.pending!.id, 'r1');
      mine.add([request(status: RequestStatus.approved)]);
      await pumpEventQueue();
      expect(cubit.state.pending, isNull);
    },
  );

  group('sending', () {
    test(
      'needs an amount and a reason; the presets are 5, 10, 20 and 50',
      () async {
        await started();
        expect(kRequestPresetRiyals, [5, 10, 20, 50]);
        expect(cubit.state.canSend, isFalse);
        cubit.selectAmount(const Money(1000));
        expect(cubit.state.canSend, isFalse);
        cubit.selectReason(RequestReason.school);
        expect(cubit.state.canSend, isTrue);
      },
    );

    test(
      'sends source=phone, then shows the pending request and refreshes the figures',
      () async {
        await started();
        when(
          () => requests.create(
            const Money(2000),
            RequestReason.transport,
            RequestSource.phone,
          ),
        ).thenAnswer((_) async => Right(request(halalas: 2000)));
        cubit.selectAmount(const Money(2000));
        cubit.selectReason(RequestReason.transport);

        await cubit.send();

        verify(
          () => requests.create(
            const Money(2000),
            RequestReason.transport,
            RequestSource.phone,
          ),
        ).called(1);
        expect(cubit.state.status, RequestMoneyStatus.sent);
        expect(cubit.state.pending!.amount, const Money(2000));
        verify(
          () => allowance.refreshMySummary(),
        ).called(2); // start + after send
      },
    );

    test(
      'offline is never queued: it fails with OFFLINE, calls once and keeps nothing to retry later (FR-073)',
      () async {
        await started();
        when(
          () => requests.create(any(), any(), any()),
        ).thenAnswer((_) async => Left(ServerFailure('x', code: 'OFFLINE')));
        cubit.selectAmount(const Money(1000));
        cubit.selectReason(RequestReason.food);

        await cubit.send();
        await pumpEventQueue();

        expect(cubit.state.status, RequestMoneyStatus.failure);
        expect(cubit.state.errorCode, 'OFFLINE');
        expect(cubit.state.pending, isNull);
        verify(() => requests.create(any(), any(), any())).called(1);
        // Only start()'s own load: a failed send is not retried or replayed later.
        verify(() => requests.refreshMine()).called(1);
      },
    );

    test(
      'REQUEST_ALREADY_PENDING shows the pending request instead of an error (US5-2)',
      () async {
        await started();
        final waiting = request(id: 'existing');
        when(() => requests.create(any(), any(), any())).thenAnswer(
          (_) async => Left(
            ServerFailure(
              'x',
              code: 'REQUEST_ALREADY_PENDING',
              statusCode: 409,
              data: {'pending': waiting.toJson()},
            ),
          ),
        );
        cubit.selectAmount(const Money(1000));
        cubit.selectReason(RequestReason.food);

        await cubit.send();

        expect(cubit.state.pending!.id, 'existing');
        expect(cubit.state.status, RequestMoneyStatus.idle);
        expect(cubit.state.errorCode, 'REQUEST_ALREADY_PENDING');
      },
    );

    test(
      'an amount above the server maximum is refused before any call',
      () async {
        await started();
        cubit.selectAmount(const Money(50001));
        cubit.selectReason(RequestReason.food);
        await cubit.send();
        expect(cubit.state.status, RequestMoneyStatus.failure);
        verifyNever(() => requests.create(any(), any(), any()));
      },
    );

    test('while a request is pending nothing more is sent', () async {
      await started();
      mine.add([request()]);
      await pumpEventQueue();
      cubit.selectAmount(const Money(1000));
      cubit.selectReason(RequestReason.food);
      await cubit.send();
      verifyNever(() => requests.create(any(), any(), any()));
    });

    test('a double tap sends one request', () async {
      await started();
      final slow = Completer<Either<Failure, AllowanceRequest>>();
      when(
        () => requests.create(any(), any(), any()),
      ).thenAnswer((_) => slow.future);
      cubit.selectAmount(const Money(1000));
      cubit.selectReason(RequestReason.food);
      final first = cubit.send();
      await cubit.send();
      slow.complete(Right(request()));
      await first;
      verify(() => requests.create(any(), any(), any())).called(1);
    });
  });

  group('cancel', () {
    test('cancels the pending request and refreshes the figures', () async {
      await started();
      mine.add([request()]);
      await pumpEventQueue();
      when(() => requests.cancel('r1')).thenAnswer(
        (_) async => Right(request(status: RequestStatus.cancelled)),
      );

      await cubit.cancelPending();

      expect(cubit.state.status, RequestMoneyStatus.cancelled);
      expect(cubit.state.pending, isNull);
      verify(() => requests.cancel('r1')).called(1);
    });

    test(
      'answered meanwhile: REQUEST_ALREADY_RESOLVED is shown and the list is reloaded',
      () async {
        await started();
        mine.add([request()]);
        await pumpEventQueue();
        when(() => requests.cancel('r1')).thenAnswer(
          (_) async => Left(
            ServerFailure(
              'x',
              code: 'REQUEST_ALREADY_RESOLVED',
              statusCode: 409,
            ),
          ),
        );

        await cubit.cancelPending();

        expect(cubit.state.errorCode, 'REQUEST_ALREADY_RESOLVED');
        verify(() => requests.refreshMine()).called(2);
      },
    );

    test(
      'offline cancel fails with OFFLINE and keeps the pending request',
      () async {
        await started();
        mine.add([request()]);
        await pumpEventQueue();
        when(
          () => requests.cancel('r1'),
        ).thenAnswer((_) async => Left(ServerFailure('x', code: 'OFFLINE')));
        await cubit.cancelPending();
        expect(cubit.state.errorCode, 'OFFLINE');
        expect(cubit.state.pending, isNotNull);
      },
    );

    test('does nothing without a pending request', () async {
      await started();
      await cubit.cancelPending();
      verifyNever(() => requests.cancel(any()));
    });
  });

  test(
    'the last answered request from the summary is kept for the status chip',
    () async {
      await started();
      self.add(
        ChildSelf(
          childUserId: 'c1',
          summary: summary(last: request(status: RequestStatus.declined)),
        ),
      );
      await pumpEventQueue();
      expect(cubit.state.lastResolved!.status, RequestStatus.declined);
    },
  );
}
