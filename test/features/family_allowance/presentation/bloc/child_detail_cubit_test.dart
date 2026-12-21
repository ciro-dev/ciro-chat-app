import 'dart:async';

import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/core/services/biometric_gate_service.dart';
import 'package:ciro_chat_app/core/services/idempotency_key_service.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/activity_item.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/activity_page.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/child_summary.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money_move.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/repositories/allowance_repository.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/repositories/family_repository.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/activity_item_model.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/child_detail_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class MockAllowanceRepository extends Mock implements AllowanceRepository {}

class MockFamilyRepository extends Mock implements FamilyRepository {}

class MockBiometricGateService extends Mock implements BiometricGateService {}

class FakeKeys implements IdempotencyKeyService {
  int n = 0;

  @override
  String next() => 'key-${++n}';
}

ChildSummary summary({
  int balance = 10000,
  FailedPayout? failedPayout,
  CardStatus card = CardStatus.active,
  int rev = 1,
}) => ChildSummary(
  childId: 'c1',
  childName: 'Sara',
  rev: rev,
  balance: Money(balance),
  spentToday: Money.zero,
  effectiveDailyLimit: const Money(5000),
  availableToday: const Money(5000),
  spentThisMonth: Money.zero,
  allowancePaidThisMonth: Money.zero,
  leftThisMonth: Money.zero,
  cardStatus: card,
  failedPayout: failedPayout,
  limits: AllowanceLimits.empty,
  updatedAt: DateTime.utc(2026, 11, 18),
);

void main() {
  late MockAllowanceRepository repository;
  late MockFamilyRepository family;
  late MockBiometricGateService gate;
  late FakeKeys keys;
  late StreamController<ChildSummary?> summaries;
  late StreamController<List<ActivityItem>> transactions;
  late ChildDetailCubit cubit;

  MoneyMoveResult moved({int parent = 5000, int child = 15000}) =>
      MoneyMoveResult(
        entryId: 'e1',
        parentBalance: Money(parent),
        summary: summary(balance: child, rev: 2),
      );

  setUpAll(() {
    registerFallbackValue(Money.zero);
  });

  setUp(() {
    repository = MockAllowanceRepository();
    family = MockFamilyRepository();
    gate = MockBiometricGateService();
    keys = FakeKeys();
    summaries = StreamController<ChildSummary?>();
    transactions = StreamController<List<ActivityItem>>.broadcast();
    when(
      () => repository.watchChildSummary('c1'),
    ).thenAnswer((_) => summaries.stream);
    when(
      () => repository.refreshChildSummary('c1'),
    ).thenAnswer((_) async => Right(summary()));
    when(
      () => repository.watchTransactions('c1'),
    ).thenAnswer((_) => transactions.stream);
    when(
      () => repository.fetchChildTransactions('c1'),
    ).thenAnswer((_) async => const Right(ActivityPage(items: [])));
    when(() => family.watchChildren()).thenAnswer((_) => const Stream.empty());
    when(
      () => gate.confirm(any()),
    ).thenAnswer((_) async => BiometricResult.passed);
    cubit = ChildDetailCubit(repository, family, gate, keys);
  });

  tearDown(() async {
    await cubit.close();
    await summaries.close();
    await transactions.close();
  });

  Future<void> loaded({ChildSummary? s}) async {
    cubit.load('c1');
    summaries.add(s ?? summary());
    await pumpEventQueue();
  }

  group('top-up and pull-back (US6)', () {
    test(
      'top-up goes through the biometric check, then the repository with a fresh key',
      () async {
        await loaded();
        when(
          () => repository.topUp('c1', const Money(5000), 'key-1'),
        ).thenAnswer((_) async => Right(moved()));
        await cubit.topUp(const Money(5000), reason: 'Confirm');
        verifyInOrder([
          () => gate.confirm('Confirm'),
          () => repository.topUp('c1', const Money(5000), 'key-1'),
        ]);
        expect(cubit.state.action, ChildAction.topUp);
        expect(cubit.state.actionStatus, ChildActionStatus.success);
        expect(cubit.state.actionErrorCode, isNull);
      },
    );

    test('pull-back goes through the biometric check too', () async {
      await loaded();
      when(
        () => repository.pullBack('c1', const Money(3000), 'key-1'),
      ).thenAnswer((_) async => Right(moved()));
      await cubit.pullBack(const Money(3000), reason: 'Confirm');
      verifyInOrder([
        () => gate.confirm('Confirm'),
        () => repository.pullBack('c1', const Money(3000), 'key-1'),
      ]);
      expect(cubit.state.actionStatus, ChildActionStatus.success);
    });

    test('a cancelled check makes no network call', () async {
      await loaded();
      when(
        () => gate.confirm(any()),
      ).thenAnswer((_) async => BiometricResult.cancelled);
      await cubit.topUp(const Money(5000), reason: 'Confirm');
      expect(cubit.state.actionStatus, ChildActionStatus.cancelled);
      verifyNever(() => repository.topUp(any(), any(), any()));
    });

    test(
      'a device without a screen lock cannot confirm and makes no call',
      () async {
        await loaded();
        when(
          () => gate.confirm(any()),
        ).thenAnswer((_) async => BiometricResult.unavailable);
        await cubit.pullBack(const Money(100), reason: 'Confirm');
        expect(cubit.state.actionStatus, ChildActionStatus.failure);
        expect(cubit.state.actionErrorCode, 'BIOMETRIC_UNAVAILABLE');
        verifyNever(() => repository.pullBack(any(), any(), any()));
      },
    );

    test(
      'a retry of the same intent reuses its Idempotency-Key; success or a new intent makes a new one',
      () async {
        await loaded();
        var calls = 0;
        when(() => repository.topUp('c1', const Money(5000), any())).thenAnswer(
          (_) async {
            calls++;
            return calls == 1
                ? Left(ServerFailure('x', code: 'OFFLINE'))
                : Right(moved());
          },
        );
        await cubit.topUp(const Money(5000), reason: 'r');
        expect(cubit.state.actionErrorCode, 'OFFLINE');
        await cubit.topUp(const Money(5000), reason: 'r');
        expect(cubit.state.actionStatus, ChildActionStatus.success);
        final used = verify(
          () => repository.topUp('c1', const Money(5000), captureAny()),
        ).captured;
        expect(used, ['key-1', 'key-1']);

        // The intent finished, so the same amount again is a new intent.
        when(
          () => repository.topUp('c1', const Money(5000), 'key-2'),
        ).thenAnswer((_) async => Right(moved()));
        await cubit.topUp(const Money(5000), reason: 'r');
        verify(
          () => repository.topUp('c1', const Money(5000), 'key-2'),
        ).called(1);
      },
    );

    test(
      'a different amount after a failure is a different intent with a new key',
      () async {
        await loaded();
        when(
          () => repository.topUp('c1', const Money(5000), 'key-1'),
        ).thenAnswer((_) async => Left(ServerFailure('x', code: 'OFFLINE')));
        when(
          () => repository.topUp('c1', const Money(6000), 'key-2'),
        ).thenAnswer((_) async => Right(moved()));
        await cubit.topUp(const Money(5000), reason: 'r');
        await cubit.topUp(const Money(6000), reason: 'r');
        expect(cubit.state.actionStatus, ChildActionStatus.success);
      },
    );

    test('INSUFFICIENT_FUNDS is mapped to its code', () async {
      await loaded();
      when(() => repository.topUp(any(), any(), any())).thenAnswer(
        (_) async => Left(ServerFailure('x', code: 'INSUFFICIENT_FUNDS')),
      );
      await cubit.topUp(const Money(5000), reason: 'r');
      expect(cubit.state.actionStatus, ChildActionStatus.failure);
      expect(cubit.state.actionErrorCode, 'INSUFFICIENT_FUNDS');
    });

    test(
      'AMOUNT_EXCEEDS_CHILD_BALANCE from the server is mapped (US6-3)',
      () async {
        await loaded();
        when(() => repository.pullBack(any(), any(), any())).thenAnswer(
          (_) async =>
              Left(ServerFailure('x', code: 'AMOUNT_EXCEEDS_CHILD_BALANCE')),
        );
        await cubit.pullBack(const Money(10000), reason: 'r');
        expect(cubit.state.actionErrorCode, 'AMOUNT_EXCEEDS_CHILD_BALANCE');
      },
    );

    test(
      'a pull-back above the cached balance is refused locally with no check and no call',
      () async {
        await loaded(s: summary(balance: 4000));
        await cubit.pullBack(const Money(4001), reason: 'r');
        expect(cubit.state.actionStatus, ChildActionStatus.failure);
        expect(cubit.state.actionErrorCode, 'AMOUNT_EXCEEDS_CHILD_BALANCE');
        verifyNever(() => gate.confirm(any()));
        verifyNever(() => repository.pullBack(any(), any(), any()));
        // Exactly the balance is fine.
        when(
          () => repository.pullBack('c1', const Money(4000), any()),
        ).thenAnswer((_) async => Right(moved()));
        await cubit.pullBack(const Money(4000), reason: 'r');
        expect(cubit.state.actionStatus, ChildActionStatus.success);
      },
    );

    test('rejects zero and negative amounts locally', () async {
      await loaded();
      await cubit.topUp(Money.zero, reason: 'r');
      expect(cubit.state.actionStatus, ChildActionStatus.failure);
      verifyNever(() => gate.confirm(any()));
    });

    test('ignores a second tap while one money action is running', () async {
      await loaded();
      final pending = Completer<Either<Failure, MoneyMoveResult>>();
      when(
        () => repository.topUp(any(), any(), any()),
      ).thenAnswer((_) => pending.future);
      final first = cubit.topUp(const Money(5000), reason: 'r');
      await pumpEventQueue();
      expect(cubit.state.actionStatus, ChildActionStatus.working);
      await cubit.topUp(const Money(5000), reason: 'r');
      pending.complete(Right(moved()));
      await first;
      verify(() => repository.topUp(any(), any(), any())).called(1);
    });
  });

  group('card pause and resume (US6-4)', () {
    test('pause goes through the biometric check and the repository', () async {
      await loaded();
      when(
        () => repository.pauseCard('c1'),
      ).thenAnswer((_) async => const Right(CardStatus.paused));
      await cubit.pauseCard(reason: 'Confirm');
      verifyInOrder([
        () => gate.confirm('Confirm'),
        () => repository.pauseCard('c1'),
      ]);
      expect(cubit.state.action, ChildAction.pauseCard);
      expect(cubit.state.actionStatus, ChildActionStatus.success);
    });

    test('resume works the same way', () async {
      await loaded(s: summary(card: CardStatus.paused));
      when(
        () => repository.resumeCard('c1'),
      ).thenAnswer((_) async => const Right(CardStatus.active));
      await cubit.resumeCard(reason: 'Confirm');
      verify(() => repository.resumeCard('c1')).called(1);
      expect(cubit.state.action, ChildAction.resumeCard);
      expect(cubit.state.actionStatus, ChildActionStatus.success);
    });

    test('a cancelled check pauses nothing; CARD_INACTIVE is mapped', () async {
      await loaded();
      when(
        () => gate.confirm(any()),
      ).thenAnswer((_) async => BiometricResult.cancelled);
      await cubit.pauseCard(reason: 'r');
      verifyNever(() => repository.pauseCard(any()));
      expect(cubit.state.actionStatus, ChildActionStatus.cancelled);

      when(
        () => gate.confirm(any()),
      ).thenAnswer((_) async => BiometricResult.passed);
      when(() => repository.pauseCard('c1')).thenAnswer(
        (_) async => Left(ServerFailure('x', code: 'CARD_INACTIVE')),
      );
      await cubit.pauseCard(reason: 'r');
      expect(cubit.state.actionErrorCode, 'CARD_INACTIVE');
    });
  });

  group('Pay now (US3)', () {
    const failed = FailedPayout(
      payoutId: 'p1',
      month: '2026-11',
      amount: Money(30000),
      failureReason: PayoutFailureReason.insufficientFunds,
      payableUntil: '2026-12-14T21:00:00.000Z',
    );

    test(
      'goes through the biometric check, then pays the failed payout from the summary',
      () async {
        await loaded(s: summary(failedPayout: failed));
        when(() => repository.payNow('c1', 'p1')).thenAnswer(
          (_) async => Right(
            PayNowResult(
              payoutId: 'p1',
              month: '2026-11',
              status: 'paid_late',
              amount: const Money(30000),
              summary: summary(rev: 3),
            ),
          ),
        );
        await cubit.payNow(reason: 'Confirm');
        verifyInOrder([
          () => gate.confirm('Confirm'),
          () => repository.payNow('c1', 'p1'),
        ]);
        expect(cubit.state.action, ChildAction.payNow);
        expect(cubit.state.actionStatus, ChildActionStatus.success);
      },
    );

    test('a cancelled check pays nothing', () async {
      await loaded(s: summary(failedPayout: failed));
      when(
        () => gate.confirm(any()),
      ).thenAnswer((_) async => BiometricResult.cancelled);
      await cubit.payNow(reason: 'r');
      expect(cubit.state.actionStatus, ChildActionStatus.cancelled);
      verifyNever(() => repository.payNow(any(), any()));
    });

    test('PAYOUT_NOT_PAYABLE and INSUFFICIENT_FUNDS are mapped', () async {
      await loaded(s: summary(failedPayout: failed));
      when(() => repository.payNow('c1', 'p1')).thenAnswer(
        (_) async => Left(ServerFailure('x', code: 'PAYOUT_NOT_PAYABLE')),
      );
      await cubit.payNow(reason: 'r');
      expect(cubit.state.actionErrorCode, 'PAYOUT_NOT_PAYABLE');

      when(() => repository.payNow('c1', 'p1')).thenAnswer(
        (_) async => Left(ServerFailure('x', code: 'INSUFFICIENT_FUNDS')),
      );
      await cubit.payNow(reason: 'r');
      expect(cubit.state.actionErrorCode, 'INSUFFICIENT_FUNDS');
    });

    test('does nothing when there is no failed payout', () async {
      await loaded();
      await cubit.payNow(reason: 'r');
      verifyNever(() => gate.confirm(any()));
      verifyNever(() => repository.payNow(any(), any()));
    });
  });

  test('acknowledgeAction returns the action state to idle', () async {
    await loaded();
    when(
      () => repository.pauseCard('c1'),
    ).thenAnswer((_) async => const Right(CardStatus.paused));
    await cubit.pauseCard(reason: 'r');
    cubit.acknowledgeAction();
    expect(cubit.state.actionStatus, ChildActionStatus.idle);
    expect(cubit.state.action, isNull);
  });

  ActivityItem item(
    String id, {
    ActivityKind kind = ActivityKind.purchase,
    int halalas = 100,
  }) => ActivityItemModel(
    id: id,
    childId: 'c1',
    occurredAt: DateTime.utc(2026, 11, 18, 10),
    kind: kind,
    direction: MoneyDirection.outgoing,
    amount: Money(halalas),
  );

  group('figures update from the summary stream (US7-1, FR-080)', () {
    test(
      'balance, spent today, spent this month and available today follow the cache',
      () async {
        await loaded();
        ChildSummary withFigures(
          int rev,
          int balance,
          int spentToday,
          int spentMonth,
          int available,
        ) => ChildSummary(
          childId: 'c1',
          childName: 'Sara',
          rev: rev,
          balance: Money(balance),
          spentToday: Money(spentToday),
          effectiveDailyLimit: const Money(5000),
          availableToday: Money(available),
          spentThisMonth: Money(spentMonth),
          allowancePaidThisMonth: Money.zero,
          leftThisMonth: Money.zero,
          cardStatus: CardStatus.active,
          limits: AllowanceLimits.empty,
          updatedAt: DateTime.utc(2026, 11, 18),
        );
        summaries.add(withFigures(2, 17500, 2500, 12500, 2500));
        await pumpEventQueue();
        expect(cubit.state.summary!.balance, const Money(17500));
        expect(cubit.state.summary!.spentToday, const Money(2500));
        expect(cubit.state.summary!.spentThisMonth, const Money(12500));
        expect(cubit.state.summary!.availableToday, const Money(2500));

        summaries.add(withFigures(3, 15000, 5000, 15000, 0));
        await pumpEventQueue();
        expect(cubit.state.summary!.balance, const Money(15000));
        expect(cubit.state.summary!.availableToday, Money.zero);
      },
    );

    test('a waiting request is part of the summary the page shows', () async {
      await loaded();
      expect(cubit.state.summary!.pendingRequest, isNull);
    });
  });

  group('the activity list pages correctly (US7-2)', () {
    test(
      'rows come from the cache stream, newest first as delivered',
      () async {
        await loaded();
        transactions.add([item('b'), item('a')]);
        await pumpEventQueue();
        expect(cubit.state.transactions.map((t) => t.id), ['b', 'a']);
      },
    );

    test('load fetches the first page and remembers there is more', () async {
      when(() => repository.fetchChildTransactions('c1')).thenAnswer(
        (_) async =>
            Right(ActivityPage(items: [item('a')], nextCursor: 'cur1')),
      );
      await loaded();
      expect(cubit.state.hasMoreTransactions, isTrue);
    });

    test(
      'loadMore follows the cursor to the next page and stops at the last one',
      () async {
        when(() => repository.fetchChildTransactions('c1')).thenAnswer(
          (_) async =>
              Right(ActivityPage(items: [item('a')], nextCursor: 'cur1')),
        );
        when(
          () => repository.fetchChildTransactions('c1', cursor: 'cur1'),
        ).thenAnswer(
          (_) async =>
              Right(ActivityPage(items: [item('b')], nextCursor: 'cur2')),
        );
        when(
          () => repository.fetchChildTransactions('c1', cursor: 'cur2'),
        ).thenAnswer((_) async => Right(ActivityPage(items: [item('c')])));
        await loaded();

        await cubit.loadMoreTransactions();
        expect(cubit.state.hasMoreTransactions, isTrue);
        await cubit.loadMoreTransactions();
        expect(cubit.state.hasMoreTransactions, isFalse);
        expect(cubit.state.loadingMore, isFalse);

        await cubit.loadMoreTransactions(); // nothing left: no extra call
        verify(
          () => repository.fetchChildTransactions('c1'),
        ).called(1); // the first page
        verify(
          () => repository.fetchChildTransactions('c1', cursor: 'cur1'),
        ).called(1);
        verify(
          () => repository.fetchChildTransactions('c1', cursor: 'cur2'),
        ).called(1);
        // Each of those verifies consumes its call, so a fourth call would fail the next line.
        verifyNever(
          () => repository.fetchChildTransactions(
            any(),
            cursor: any(named: 'cursor'),
          ),
        );
      },
    );

    test(
      'loadMore does nothing before the first page arrived, and never overlaps itself',
      () async {
        await cubit.loadMoreTransactions();
        verifyNever(
          () => repository.fetchChildTransactions(
            any(),
            cursor: any(named: 'cursor'),
          ),
        );

        when(() => repository.fetchChildTransactions('c1')).thenAnswer(
          (_) async =>
              Right(ActivityPage(items: [item('a')], nextCursor: 'cur1')),
        );
        final slow = Completer<Either<Failure, ActivityPage>>();
        when(
          () => repository.fetchChildTransactions('c1', cursor: 'cur1'),
        ).thenAnswer((_) => slow.future);
        await loaded();
        final first = cubit.loadMoreTransactions();
        await cubit.loadMoreTransactions();
        slow.complete(const Right(ActivityPage(items: [])));
        await first;
        verify(
          () => repository.fetchChildTransactions('c1', cursor: 'cur1'),
        ).called(1);
      },
    );

    test(
      'an offline page keeps the cached rows and reports the error',
      () async {
        when(
          () => repository.fetchChildTransactions('c1'),
        ).thenAnswer((_) async => Left(ServerFailure('x', code: 'OFFLINE')));
        await loaded();
        expect(cubit.state.errorCode, 'OFFLINE');
        transactions.add([item('a')]);
        await pumpEventQueue();
        expect(cubit.state.transactions, hasLength(1));
      },
    );
  });

  group('unlink (US8)', () {
    test(
      'goes through the biometric check, then unlinks and reports the returned balance',
      () async {
        await loaded();
        when(
          () => family.unlinkChild('c1'),
        ).thenAnswer((_) async => const Right(Money(4550)));
        await cubit.unlink(reason: 'Confirm unlinking');
        verifyInOrder([
          () => gate.confirm('Confirm unlinking'),
          () => family.unlinkChild('c1'),
        ]);
        expect(cubit.state.action, ChildAction.unlink);
        expect(cubit.state.actionStatus, ChildActionStatus.success);
        expect(cubit.state.unlinkedReturned, const Money(4550));
      },
    );

    test('a cancelled check unlinks nothing', () async {
      await loaded();
      when(
        () => gate.confirm(any()),
      ).thenAnswer((_) async => BiometricResult.cancelled);
      await cubit.unlink(reason: 'r');
      expect(cubit.state.actionStatus, ChildActionStatus.cancelled);
      verifyNever(() => family.unlinkChild(any()));
    });

    test('a device with no screen lock cannot unlink', () async {
      await loaded();
      when(
        () => gate.confirm(any()),
      ).thenAnswer((_) async => BiometricResult.unavailable);
      await cubit.unlink(reason: 'r');
      expect(cubit.state.actionErrorCode, 'BIOMETRIC_UNAVAILABLE');
      verifyNever(() => family.unlinkChild(any()));
    });

    test(
      'offline is online-only: it fails with OFFLINE and nothing is queued',
      () async {
        await loaded();
        when(
          () => family.unlinkChild('c1'),
        ).thenAnswer((_) async => Left(ServerFailure('x', code: 'OFFLINE')));
        await cubit.unlink(reason: 'r');
        expect(cubit.state.actionStatus, ChildActionStatus.failure);
        expect(cubit.state.actionErrorCode, 'OFFLINE');
        expect(cubit.state.unlinkedReturned, isNull);
      },
    );

    test('CHILD_NOT_FOUND (already unlinked elsewhere) is mapped', () async {
      await loaded();
      when(() => family.unlinkChild('c1')).thenAnswer(
        (_) async => Left(ServerFailure('x', code: 'CHILD_NOT_FOUND')),
      );
      await cubit.unlink(reason: 'r');
      expect(cubit.state.actionErrorCode, 'CHILD_NOT_FOUND');
    });

    test('it does not run twice at once', () async {
      await loaded();
      final slow = Completer<Either<Failure, Money>>();
      when(() => family.unlinkChild('c1')).thenAnswer((_) => slow.future);
      final first = cubit.unlink(reason: 'r');
      await pumpEventQueue();
      await cubit.unlink(reason: 'r');
      slow.complete(const Right(Money.zero));
      await first;
      verify(() => family.unlinkChild('c1')).called(1);
    });
  });
}
