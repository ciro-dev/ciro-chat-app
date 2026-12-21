import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/features/family_allowance/data/datasources/allowance_api.dart';
import 'package:ciro_chat_app/features/family_allowance/data/datasources/allowance_dev_remote_data_source.dart';
import 'package:ciro_chat_app/features/family_allowance/data/datasources/allowance_local_data_source.dart';
import 'package:ciro_chat_app/features/family_allowance/data/datasources/allowance_remote_data_source.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/child_summary_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/money_move_models.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/simulation_models.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/wallet_balance_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/repositories/allowance_dev_repository_impl.dart';
import 'package:ciro_chat_app/features/family_allowance/data/repositories/allowance_repository_impl.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/child_summary.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/spending_category.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockRemote extends Mock implements AllowanceRemoteDataSource {}

class MockDevRemote extends Mock implements AllowanceDevRemoteDataSource {}

ChildSummaryModel summary({
  int rev = 2,
  int balance = 15000,
  CardStatus card = CardStatus.active,
}) => ChildSummaryModel(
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
  limits: AllowanceLimits.empty,
  updatedAt: DateTime.utc(2026, 11, 18),
);

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    registerFallbackValue(Money.zero);
    registerFallbackValue(SpendingCategory.foodDining);
  });

  late AllowanceLocalDataSource local;
  late MockRemote remote;
  late AllowanceRepositoryImpl repository;

  setUp(() {
    local = AllowanceLocalDataSource.withOpener(() async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await AllowanceLocalDataSource.createSchema(db);
      return db;
    });
    remote = MockRemote();
    repository = AllowanceRepositoryImpl(remote, local);
  });

  tearDown(() => local.dispose());

  MoneyMoveResultModel moved({int parent = 4000, int child = 16000}) =>
      MoneyMoveResultModel(
        entryId: 'e1',
        parentBalance: Money(parent),
        summary: summary(balance: child),
      );

  group('money moves write the new figures to the cache', () {
    test('a top-up updates the child summary and the parent balance', () async {
      await local.upsertParentWallet(
        const ParentWallet(accountId: 'w1', balance: Money(14000)),
      );
      when(
        () => remote.topUp('c1', const Money(10000), 'k'),
      ).thenAnswer((_) async => moved(parent: 4000));

      final result = await repository.topUp('c1', const Money(10000), 'k');

      expect(result.isRight(), isTrue);
      expect((await local.getChildSummary('c1'))!.balance, const Money(16000));
      final wallet = (await local.getParentWallet())!;
      expect(wallet.accountId, 'w1');
      expect(wallet.balance, const Money(4000));
    });

    test(
      'a pull-back does the same with the parent balance going up',
      () async {
        await local.upsertParentWallet(
          const ParentWallet(accountId: 'w1', balance: Money(4000)),
        );
        when(
          () => remote.pullBack('c1', const Money(3000), 'k'),
        ).thenAnswer((_) async => moved(parent: 7000, child: 5000));
        await repository.pullBack('c1', const Money(3000), 'k');
        expect((await local.getParentWallet())!.balance, const Money(7000));
        expect((await local.getChildSummary('c1'))!.balance, const Money(5000));
      },
    );

    test(
      'with no cached wallet yet it fetches the wallet instead of inventing an account id',
      () async {
        when(
          () => remote.topUp(any(), any(), any()),
        ).thenAnswer((_) async => moved());
        when(() => remote.getMyWallet()).thenAnswer(
          (_) async =>
              const WalletBalanceModel(accountId: 'w9', balance: Money(4000)),
        );
        await repository.topUp('c1', const Money(1000), 'k');
        expect((await local.getParentWallet())!.accountId, 'w9');
      },
    );

    test(
      'a failure comes back as Left with its code and writes nothing',
      () async {
        when(() => remote.topUp(any(), any(), any())).thenThrow(
          AllowanceApiException(
            ServerFailure('x', code: 'INSUFFICIENT_FUNDS', statusCode: 409),
          ),
        );
        final result = await repository.topUp('c1', const Money(100000), 'k');
        expect(result.isLeft(), isTrue);
        result.fold(
          (f) => expect((f as ServerFailure).code, 'INSUFFICIENT_FUNDS'),
          (_) => fail('expected Left'),
        );
        expect(await local.getChildSummary('c1'), isNull);
        expect(await local.getParentWallet(), isNull);
      },
    );
  });

  test(
    'refreshMyWallet stores the wallet for the balance card (FR-026)',
    () async {
      when(() => remote.getMyWallet()).thenAnswer(
        (_) async =>
            const WalletBalanceModel(accountId: 'w1', balance: Money(17500)),
      );
      final result = await repository.refreshMyWallet();
      expect(result.isRight(), isTrue);
      expect((await local.getParentWallet())!.balance, const Money(17500));
      expect(await repository.watchParentWallet().first, isNotNull);
    },
  );

  group('Pay now', () {
    PayNowResultModel paid() => PayNowResultModel(
      payoutId: 'p1',
      month: '2026-11',
      status: 'paid_late',
      amount: const Money(30000),
      summary: summary(rev: 5, balance: 40000),
    );

    test(
      'caches the summary and refreshes the wallet, whose balance went down',
      () async {
        when(() => remote.payNow('c1', 'p1')).thenAnswer((_) async => paid());
        when(() => remote.getMyWallet()).thenAnswer(
          (_) async =>
              const WalletBalanceModel(accountId: 'w1', balance: Money(2000)),
        );
        final result = await repository.payNow('c1', 'p1');
        expect(result.isRight(), isTrue);
        expect(
          (await local.getChildSummary('c1'))!.balance,
          const Money(40000),
        );
        expect((await local.getParentWallet())!.balance, const Money(2000));
      },
    );

    test(
      'a failing wallet refresh does not turn a successful payment into a failure',
      () async {
        when(() => remote.payNow('c1', 'p1')).thenAnswer((_) async => paid());
        when(
          () => remote.getMyWallet(),
        ).thenThrow(AllowanceApiException(ServerFailure('x', code: 'OFFLINE')));
        expect((await repository.payNow('c1', 'p1')).isRight(), isTrue);
      },
    );

    test('PAYOUT_NOT_PAYABLE comes back as a failure', () async {
      when(() => remote.payNow(any(), any())).thenThrow(
        AllowanceApiException(
          ServerFailure('x', code: 'PAYOUT_NOT_PAYABLE', statusCode: 409),
        ),
      );
      final result = await repository.payNow('c1', 'p1');
      result.fold(
        (f) => expect((f as ServerFailure).code, 'PAYOUT_NOT_PAYABLE'),
        (_) => fail('expected Left'),
      );
    });
  });

  group('card pause / resume', () {
    test(
      'pausing returns the status and pulls the new summary into the cache',
      () async {
        when(
          () => remote.pauseCard('c1'),
        ).thenAnswer((_) async => CardStatus.paused);
        when(
          () => remote.getChildSummary('c1'),
        ).thenAnswer((_) async => summary(card: CardStatus.paused));
        final result = await repository.pauseCard('c1');
        expect(result.getOrElse((_) => CardStatus.inactive), CardStatus.paused);
        expect(
          (await local.getChildSummary('c1'))!.cardStatus,
          CardStatus.paused,
        );
      },
    );

    test(
      'a failing summary refresh does not fail the pause (the socket event follows)',
      () async {
        when(
          () => remote.resumeCard('c1'),
        ).thenAnswer((_) async => CardStatus.active);
        when(
          () => remote.getChildSummary('c1'),
        ).thenThrow(AllowanceApiException(ServerFailure('x', code: 'OFFLINE')));
        expect((await repository.resumeCard('c1')).isRight(), isTrue);
      },
    );

    test('CARD_INACTIVE comes back as a failure', () async {
      when(() => remote.pauseCard('c1')).thenThrow(
        AllowanceApiException(
          ServerFailure('x', code: 'CARD_INACTIVE', statusCode: 409),
        ),
      );
      expect((await repository.pauseCard('c1')).isLeft(), isTrue);
    });
  });

  group('AllowanceDevRepositoryImpl', () {
    late MockDevRemote devRemote;
    late AllowanceDevRepositoryImpl dev;

    setUp(() {
      devRemote = MockDevRemote();
      dev = AllowanceDevRepositoryImpl(devRemote, local);
    });

    test('a parent acting for a child feeds the children cache', () async {
      when(
        () => devRemote.simulatePurchase(
          childId: 'c1',
          merchantName: any(named: 'merchantName'),
          category: any(named: 'category'),
          amount: any(named: 'amount'),
        ),
      ).thenAnswer(
        (_) async => SimulatedPurchaseModel(
          transactionId: 't1',
          approved: true,
          summary: summary(balance: 17500),
        ),
      );
      await dev.simulatePurchase(
        childId: 'c1',
        merchantName: 'Cafe',
        category: SpendingCategory.foodDining,
        amount: const Money(2500),
      );
      expect((await local.getChildSummary('c1'))!.balance, const Money(17500));
      expect(await local.getChildSelf(), isNull);
    });

    test('a child acting on their own card feeds their own cache', () async {
      when(
        () => devRemote.simulatePurchase(
          childId: null,
          merchantName: any(named: 'merchantName'),
          category: any(named: 'category'),
          amount: any(named: 'amount'),
        ),
      ).thenAnswer(
        (_) async => SimulatedPurchaseModel(
          transactionId: 't1',
          approved: true,
          summary: summary(balance: 17500),
        ),
      );
      await dev.simulatePurchase(
        merchantName: 'Cafe',
        category: SpendingCategory.foodDining,
        amount: const Money(2500),
      );
      expect(
        (await local.getChildSelf())!.summary!.balance,
        const Money(17500),
      );
      expect(await local.getChildSummary('c1'), isNull);
    });

    test('a parent top-up updates the cached wallet balance', () async {
      await local.upsertParentWallet(
        const ParentWallet(accountId: 'w1', balance: Money(1000)),
      );
      when(
        () => devRemote.simulateParentTopUp(
          amount: any(named: 'amount'),
          idempotencyKey: 'k',
        ),
      ).thenAnswer(
        (_) async =>
            const ParentTopUpModel(entryId: 'e', balance: Money(11000)),
      );
      final result = await dev.simulateParentTopUp(
        amount: const Money(10000),
        idempotencyKey: 'k',
      );
      expect(result.isRight(), isTrue);
      expect((await local.getParentWallet())!.balance, const Money(11000));
    });

    test('a backend failure comes back as Left with its code', () async {
      when(() => devRemote.runJob(job: 'payouts', asOf: null)).thenThrow(
        AllowanceApiException(
          ServerFailure('x', code: 'LEDGER_UNAVAILABLE', statusCode: 503),
        ),
      );
      final result = await dev.runJob(job: 'payouts');
      result.fold(
        (f) => expect((f as ServerFailure).code, 'LEDGER_UNAVAILABLE'),
        (_) => fail('expected Left'),
      );
    });
  });
}
