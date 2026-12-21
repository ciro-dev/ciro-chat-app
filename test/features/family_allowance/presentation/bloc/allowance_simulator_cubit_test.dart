import 'dart:async';

import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/core/services/idempotency_key_service.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/activity_item.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/child_summary.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/simulation.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/spending_category.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/repositories/allowance_dev_repository.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/repositories/family_repository.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/allowance_simulator_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class MockDevRepository extends Mock implements AllowanceDevRepository {}

class MockFamilyRepository extends Mock implements FamilyRepository {}

class FakeKeys implements IdempotencyKeyService {
  int n = 0;

  @override
  String next() => 'key-${++n}';
}

void main() {
  const child = ChildListItem(
    childId: 'c1',
    name: 'Sara',
    rev: 1,
    balance: Money(20000),
    spentToday: Money.zero,
    cardStatus: CardStatus.active,
    hasPendingRequest: false,
  );

  late MockDevRepository repo;
  late MockFamilyRepository family;
  late FakeKeys keys;
  late AllowanceSimulatorCubit cubit;

  setUpAll(() {
    registerFallbackValue(SpendingCategory.foodDining);
    registerFallbackValue(Money.zero);
  });

  setUp(() {
    repo = MockDevRepository();
    family = MockFamilyRepository();
    keys = FakeKeys();
    when(() => family.getCachedFamilyState()).thenAnswer(
      (_) async =>
          const FamilyState(role: FamilyRole.parent, children: [child]),
    );
    cubit = AllowanceSimulatorCubit(repo, family, keys);
  });

  tearDown(() => cubit.close());

  SimulatedPurchase approved(String id) =>
      SimulatedPurchase(transactionId: id, approved: true);

  Future<void> started() async {
    await cubit.start();
  }

  group('start', () {
    test(
      'a parent picks from the children and defaults to the first',
      () async {
        await started();
        expect(cubit.state.role, FamilyRole.parent);
        expect(cubit.state.children, [child]);
        expect(cubit.state.selectedChildId, 'c1');
      },
    );

    test('a child acts on their own card with no child id', () async {
      when(
        () => family.getCachedFamilyState(),
      ).thenAnswer((_) async => const FamilyState(role: FamilyRole.child));
      await started();
      expect(cubit.state.selectedChildId, isNull);
      when(
        () => repo.simulatePurchase(
          childId: any(named: 'childId'),
          merchantName: any(named: 'merchantName'),
          category: any(named: 'category'),
          amount: any(named: 'amount'),
        ),
      ).thenAnswer((_) async => Right(approved('t1')));
      await cubit.purchase(
        merchantName: 'Cafe',
        category: SpendingCategory.foodDining,
        amount: const Money(500),
      );
      verify(
        () => repo.simulatePurchase(
          childId: null,
          merchantName: 'Cafe',
          category: SpendingCategory.foodDining,
          amount: const Money(500),
        ),
      ).called(1);
    });
  });

  group('purchase', () {
    test('shows the outcome and the decline reason', () async {
      await started();
      when(
        () => repo.simulatePurchase(
          childId: 'c1',
          merchantName: 'Toy Store',
          category: SpendingCategory.gaming,
          amount: const Money(3001),
        ),
      ).thenAnswer(
        (_) async => const Right(
          SimulatedPurchase(
            transactionId: 't9',
            approved: false,
            declineReason: DeclineReason.overPerPurchaseLimit,
          ),
        ),
      );
      await cubit.purchase(
        merchantName: 'Toy Store',
        category: SpendingCategory.gaming,
        amount: const Money(3001),
      );
      final result = cubit.state.results.single;
      expect(result.kind, SimulatorResultKind.purchase);
      expect(result.approved, isFalse);
      expect(result.declineReason, DeclineReason.overPerPurchaseLimit);
      expect(result.amount, const Money(3001));
      expect(cubit.state.busy, isFalse);
    });

    test('an approved purchase can be refunded later', () async {
      await started();
      when(
        () => repo.simulatePurchase(
          childId: any(named: 'childId'),
          merchantName: any(named: 'merchantName'),
          category: any(named: 'category'),
          amount: any(named: 'amount'),
        ),
      ).thenAnswer((_) async => Right(approved('t1')));
      await cubit.purchase(
        merchantName: 'Cafe',
        category: SpendingCategory.foodDining,
        amount: const Money(2500),
      );
      expect(cubit.state.refundable.map((p) => p.transactionId), ['t1']);
    });

    test('a failure is shown by its backend code', () async {
      await started();
      when(
        () => repo.simulatePurchase(
          childId: any(named: 'childId'),
          merchantName: any(named: 'merchantName'),
          category: any(named: 'category'),
          amount: any(named: 'amount'),
        ),
      ).thenAnswer(
        (_) async => Left(ServerFailure('x', code: 'LEDGER_UNAVAILABLE')),
      );
      await cubit.purchase(
        merchantName: 'Cafe',
        category: SpendingCategory.foodDining,
        amount: const Money(100),
      );
      expect(cubit.state.results.single.errorCode, 'LEDGER_UNAVAILABLE');
    });
  });

  group('simultaneous purchases (FR-062)', () {
    test(
      'N requests are all started together through Future.wait, not awaited one by one',
      () async {
        await started();
        final completers = <Completer<Either<Failure, SimulatedPurchase>>>[];
        when(
          () => repo.simulatePurchase(
            childId: any(named: 'childId'),
            merchantName: any(named: 'merchantName'),
            category: any(named: 'category'),
            amount: any(named: 'amount'),
          ),
        ).thenAnswer((_) {
          final c = Completer<Either<Failure, SimulatedPurchase>>();
          completers.add(c);
          return c.future;
        });

        final run = cubit.purchaseSimultaneous(
          count: 5,
          merchantName: 'Cafe',
          category: SpendingCategory.foodDining,
          amount: const Money(3000),
        );
        await pumpEventQueue();
        // All five are in flight before any has completed.
        expect(completers, hasLength(5));
        expect(cubit.state.busy, isTrue);

        for (var i = 0; i < completers.length; i++) {
          completers[i].complete(
            Right(
              i == 0
                  ? approved('t0')
                  : SimulatedPurchase(
                      transactionId: 't$i',
                      approved: false,
                      declineReason: DeclineReason.overDailyLimit,
                    ),
            ),
          );
        }
        await run;
        expect(cubit.state.busy, isFalse);
        expect(cubit.state.results, hasLength(5));
        expect(
          cubit.state.results.where((r) => r.approved == true),
          hasLength(1),
        );
        expect(
          cubit.state.results.where(
            (r) => r.declineReason == DeclineReason.overDailyLimit,
          ),
          hasLength(4),
        );
      },
    );

    test('the count is clamped to 1..50', () async {
      await started();
      when(
        () => repo.simulatePurchase(
          childId: any(named: 'childId'),
          merchantName: any(named: 'merchantName'),
          category: any(named: 'category'),
          amount: any(named: 'amount'),
        ),
      ).thenAnswer((_) async => Right(approved('t')));
      await cubit.purchaseSimultaneous(
        count: 500,
        merchantName: 'Cafe',
        category: SpendingCategory.foodDining,
        amount: const Money(100),
      );
      expect(
        cubit.state.results,
        hasLength(AllowanceSimulatorCubit.maxSimultaneous),
      );
    });
  });

  group('refund', () {
    setUp(() {
      when(
        () => repo.simulatePurchase(
          childId: any(named: 'childId'),
          merchantName: any(named: 'merchantName'),
          category: any(named: 'category'),
          amount: any(named: 'amount'),
        ),
      ).thenAnswer((_) async => Right(approved('t1')));
    });

    Future<void> bought() async {
      await started();
      await cubit.purchase(
        merchantName: 'Cafe',
        category: SpendingCategory.foodDining,
        amount: const Money(2500),
      );
    }

    test(
      'the refund amount is validated against what is left of the purchase',
      () async {
        await bought();
        await cubit.refund(originalTransactionId: 't1', amount: Money.zero);
        expect(cubit.state.errorCode, 'amount');
        await cubit.refund(
          originalTransactionId: 't1',
          amount: const Money(2501),
        );
        expect(cubit.state.errorCode, 'amount');
        await cubit.refund(
          originalTransactionId: 'unknown',
          amount: const Money(100),
        );
        expect(cubit.state.errorCode, 'amount');
        verifyNever(
          () => repo.simulateRefund(
            childId: any(named: 'childId'),
            originalTransactionId: any(named: 'originalTransactionId'),
            amount: any(named: 'amount'),
          ),
        );
      },
    );

    test(
      'a valid refund goes through and lowers what is left to refund',
      () async {
        await bought();
        when(
          () => repo.simulateRefund(
            childId: 'c1',
            originalTransactionId: 't1',
            amount: const Money(1000),
          ),
        ).thenAnswer(
          (_) async => const Right(
            SimulatedRefund(
              transactionId: 'r1',
              creditedTo: RefundRecipient.child,
            ),
          ),
        );
        await cubit.refund(
          originalTransactionId: 't1',
          amount: const Money(1000),
        );
        expect(cubit.state.errorCode, isNull);
        expect(cubit.state.results.first.kind, SimulatorResultKind.refund);
        expect(cubit.state.refundable.single.remaining, const Money(1500));

        await cubit.refund(
          originalTransactionId: 't1',
          amount: const Money(1501),
        );
        expect(cubit.state.errorCode, 'amount');
      },
    );

    test(
      'a server refusal is shown by its code and leaves the remaining amount alone',
      () async {
        await bought();
        when(
          () => repo.simulateRefund(
            childId: any(named: 'childId'),
            originalTransactionId: any(named: 'originalTransactionId'),
            amount: any(named: 'amount'),
          ),
        ).thenAnswer(
          (_) async =>
              Left(ServerFailure('x', code: 'REFUND_EXCEEDS_REMAINING')),
        );
        await cubit.refund(
          originalTransactionId: 't1',
          amount: const Money(100),
        );
        expect(cubit.state.results.first.errorCode, 'REFUND_EXCEEDS_REMAINING');
        expect(cubit.state.refundable.single.remaining, const Money(2500));
      },
    );
  });

  group('parent top-up (FR-061)', () {
    test('each tap uses a new Idempotency-Key', () async {
      await started();
      when(
        () => repo.simulateParentTopUp(
          amount: any(named: 'amount'),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenAnswer(
        (_) async =>
            const Right(ParentTopUp(entryId: 'e', balance: Money(10000))),
      );
      await cubit.parentTopUp(const Money(10000));
      await cubit.parentTopUp(const Money(10000));
      final used = verify(
        () => repo.simulateParentTopUp(
          amount: const Money(10000),
          idempotencyKey: captureAny(named: 'idempotencyKey'),
        ),
      ).captured;
      expect(used, ['key-1', 'key-2']);
      expect(cubit.state.results.first.kind, SimulatorResultKind.topUp);
    });

    test('rejects a zero amount without calling the backend', () async {
      await started();
      await cubit.parentTopUp(Money.zero);
      expect(cubit.state.errorCode, 'amount');
      verifyNever(
        () => repo.simulateParentTopUp(
          amount: any(named: 'amount'),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      );
    });
  });

  group('jobs (US3)', () {
    test(
      'runs a scheduled job with an optional as-of date and shows how many it processed',
      () async {
        await started();
        final asOf = DateTime.utc(2026, 12, 15, 4);
        when(() => repo.runJob(job: 'payouts', asOf: asOf)).thenAnswer(
          (_) async => const Right(JobRun(job: 'payouts', processed: 2)),
        );
        when(() => repo.runJob(job: 'reminders', asOf: null)).thenAnswer(
          (_) async => const Right(JobRun(job: 'reminders', processed: 0)),
        );
        await cubit.runJob('payouts', asOf: asOf);
        await cubit.runJob('reminders');
        expect(
          cubit.state.results.map((r) => (r.kind, r.job, r.processed)).toList(),
          [
            (SimulatorResultKind.job, 'reminders', 0),
            (SimulatorResultKind.job, 'payouts', 2),
          ],
        );
      },
    );
  });
}
