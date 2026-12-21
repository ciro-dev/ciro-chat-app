import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/features/family_allowance/data/datasources/allowance_local_data_source.dart';
import 'package:ciro_chat_app/features/family_allowance/data/datasources/allowance_remote_data_source.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/activity_item_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/activity_page_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/allowance_settings_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/child_summary_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/family_state_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/repositories/allowance_repository_impl.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/activity_item.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/child_summary.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/repositories/family_repository.dart';
import 'package:ciro_chat_app/features/family_allowance/data/datasources/allowance_api.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/child_allowance_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockRemote extends Mock implements AllowanceRemoteDataSource {}

class MockFamilyRepository extends Mock implements FamilyRepository {}

ChildSummaryModel summary({
  int rev = 5,
  int balance = 17500,
  int available = 2500,
  int left = 17500,
}) => ChildSummaryModel(
  childId: 'c1',
  childName: 'Sara',
  rev: rev,
  balance: Money(balance),
  spentToday: const Money(2500),
  effectiveDailyLimit: const Money(5000),
  availableToday: Money(available),
  spentThisMonth: const Money(12500),
  allowancePaidThisMonth: const Money(30000),
  leftThisMonth: Money(left),
  cardStatus: CardStatus.active,
  limits: const AllowanceLimits(
    dailyLimit: Money(5000),
    perPurchaseMax: Money(3000),
    maxRequest: Money(50000),
  ),
  nextDay: NextDay(
    startsAt: DateTime.utc(2026, 11, 18, 21),
    availableToday: const Money(5000),
  ),
  updatedAt: DateTime.utc(2026, 11, 18, 15),
);

AllowanceSettingsModel settings() => const AllowanceSettingsModel(
  childId: 'c1',
  monthlyAmount: Money(30000),
  payoutDay: 15,
  dailyLimit: Money(5000),
  perPurchaseMax: Money(3000),
  blockedCategories: [],
  alwaysBlockedCategories: [],
  purchaseNotifications: true,
);

ActivityItemModel row(
  String id, {
  int minute = 0,
  int halalas = 100,
  ActivityKind kind = ActivityKind.purchase,
}) => ActivityItemModel(
  id: id,
  childId: 'c1',
  occurredAt: DateTime.utc(2026, 11, 18, 10, minute),
  kind: kind,
  direction: MoneyDirection.outgoing,
  amount: Money(halalas),
);

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late AllowanceLocalDataSource local;
  late MockRemote remote;
  late MockFamilyRepository family;
  late AllowanceRepositoryImpl repository;
  late ChildAllowanceCubit cubit;

  setUp(() async {
    local = AllowanceLocalDataSource.withOpener(() async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await AllowanceLocalDataSource.createSchema(db);
      return db;
    });
    remote = MockRemote();
    family = MockFamilyRepository();
    when(
      () => family.watchFamilyState(),
    ).thenAnswer((_) => const Stream.empty());
    repository = AllowanceRepositoryImpl(remote, local);
    cubit = ChildAllowanceCubit(repository, family);
  });

  tearDown(() async {
    await cubit.close();
    await local.dispose();
  });

  void serverOnline({
    int rev = 5,
    List<ActivityItemModel>? items,
    String? nextCursor,
  }) {
    when(
      () => remote.getMySummary(),
    ).thenAnswer((_) async => summary(rev: rev));
    when(() => remote.getMySettings()).thenAnswer((_) async => settings());
    when(
      () => remote.getMyTransactions(
        childId: any(named: 'childId'),
        cursor: any(named: 'cursor'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer(
      (_) async =>
          ActivityPageModel(items: items ?? [row('a')], nextCursor: nextCursor),
    );
  }

  void serverOffline() {
    final offline = AllowanceApiException(
      ServerFailure('No Internet Connection', code: 'OFFLINE'),
    );
    when(() => remote.getMySummary()).thenThrow(offline);
    when(() => remote.getMySettings()).thenThrow(offline);
    when(
      () => remote.getMyTransactions(
        childId: any(named: 'childId'),
        cursor: any(named: 'cursor'),
        limit: any(named: 'limit'),
      ),
    ).thenThrow(offline);
  }

  Future<void> eventually(bool Function() check) async {
    for (var i = 0; i < 200; i++) {
      if (check()) return;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    fail('condition not met: ${cubit.state}');
  }

  test(
    'the three figures and the reset time come from the cache once loaded (US4-1)',
    () async {
      serverOnline();
      cubit.start();
      await eventually(
        () =>
            cubit.state.summary != null && cubit.state.transactions.isNotEmpty,
      );

      final s = cubit.state.summary!;
      expect(s.availableToday, const Money(2500));
      expect(s.leftThisMonth, const Money(17500));
      expect(s.balance, const Money(17500));
      expect(s.nextDay!.startsAt, DateTime.utc(2026, 11, 18, 21));
      expect(cubit.state.settings!.dailyLimit, const Money(5000));
      expect(cubit.state.isOffline, isFalse);
      expect(cubit.state.syncedAt, isNotNull);
    },
  );

  test(
    'offline: the cached figures stay with their last-updated time and the cubit says offline (FR-074)',
    () async {
      // Cache filled by an earlier online session.
      await local.replaceFamily(const FamilyStateModel(role: FamilyRole.child));
      await local.upsertChildSelfSummary(summary());
      await local.upsertChildSelfSettings(settings());
      await local.upsertTransactions([row('old')]);
      serverOffline();

      cubit.start();
      await eventually(() => cubit.state.isOffline);

      expect(cubit.state.summary!.balance, const Money(17500));
      expect(cubit.state.syncedAt, isNotNull);
      expect(cubit.state.errorCode, 'OFFLINE');
      expect(cubit.state.transactions.map((t) => t.id), ['old']);
    },
  );

  test(
    'a socket update with a lower rev is ignored; a newer one replaces it',
    () async {
      serverOnline(rev: 10);
      cubit.start();
      await eventually(() => cubit.state.summary?.rev == 10);

      // allowanceUpdated arrives late and out of order.
      expect(
        await local.upsertChildSelfSummary(summary(rev: 9, balance: 99999)),
        isFalse,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(cubit.state.summary!.rev, 10);
      expect(cubit.state.summary!.balance, const Money(17500));

      expect(
        await local.upsertChildSelfSummary(summary(rev: 11, balance: 12000)),
        isTrue,
      );
      await eventually(() => cubit.state.summary?.rev == 11);
      expect(cubit.state.summary!.balance, const Money(12000));
    },
  );

  test(
    'a push-triggered refresh at the same rev still updates day-scoped figures (equal rev accepted)',
    () async {
      serverOnline(rev: 10);
      cubit.start();
      await eventually(() => cubit.state.summary?.rev == 10);
      expect(
        await local.upsertChildSelfSummary(summary(rev: 10, available: 5000)),
        isTrue,
      );
      await eventually(
        () => cubit.state.summary?.availableToday == const Money(5000),
      );
    },
  );

  group('transactions with loadMore (US4-2)', () {
    test(
      'rows follow the cache; the next page loads by cursor and rows merge newest first',
      () async {
        when(() => remote.getMySummary()).thenAnswer((_) async => summary());
        when(() => remote.getMySettings()).thenAnswer((_) async => settings());
        when(
          () => remote.getMyTransactions(
            childId: 'c1',
            cursor: null,
            limit: any(named: 'limit'),
          ),
        ).thenAnswer(
          (_) async => ActivityPageModel(
            items: [row('b', minute: 20), row('a', minute: 10)],
            nextCursor: 'cur1',
          ),
        );
        when(
          () => remote.getMyTransactions(
            childId: 'c1',
            cursor: 'cur1',
            limit: any(named: 'limit'),
          ),
        ).thenAnswer(
          (_) async => ActivityPageModel(items: [row('older', minute: 1)]),
        );

        cubit.start();
        await eventually(() => cubit.state.transactions.length == 2);
        expect(cubit.state.hasMoreTransactions, isTrue);
        expect(cubit.state.transactions.map((t) => t.id), ['b', 'a']);

        await cubit.loadMore();
        await eventually(() => cubit.state.transactions.length == 3);
        expect(cubit.state.transactions.map((t) => t.id), ['b', 'a', 'older']);
        expect(cubit.state.hasMoreTransactions, isFalse);
        expect(cubit.state.loadingMore, isFalse);
      },
    );

    test('loadMore on the last page makes no call', () async {
      serverOnline(nextCursor: null);
      cubit.start();
      await eventually(() => cubit.state.transactions.isNotEmpty);
      await cubit.loadMore();
      verify(
        () => remote.getMyTransactions(
          childId: any(named: 'childId'),
          cursor: any(named: 'cursor'),
          limit: any(named: 'limit'),
        ),
      ).called(1);
    });

    test('a declined purchase keeps its reason in the row', () async {
      serverOnline(
        items: [
          ActivityItemModel(
            id: 'd1',
            childId: 'c1',
            occurredAt: DateTime.utc(2026, 11, 18, 11),
            kind: ActivityKind.purchaseDeclined,
            direction: MoneyDirection.none,
            amount: const Money(3000),
            merchantName: 'Toy Store',
            declineReason: DeclineReason.overDailyLimit,
          ),
        ],
      );
      cubit.start();
      await eventually(() => cubit.state.transactions.isNotEmpty);
      expect(
        cubit.state.transactions.single.declineReason,
        DeclineReason.overDailyLimit,
      );
      expect(cubit.state.transactions.single.merchantName, 'Toy Store');
    });

    test(
      'an offline loadMore keeps what is shown and reports offline',
      () async {
        serverOnline(nextCursor: 'cur1');
        cubit.start();
        await eventually(() => cubit.state.hasMoreTransactions);
        when(
          () => remote.getMyTransactions(
            childId: 'c1',
            cursor: 'cur1',
            limit: any(named: 'limit'),
          ),
        ).thenThrow(AllowanceApiException(ServerFailure('x', code: 'OFFLINE')));
        await cubit.loadMore();
        expect(cubit.state.isOffline, isTrue);
        expect(cubit.state.transactions, isNotEmpty);
        expect(cubit.state.loadingMore, isFalse);
        expect(cubit.state.hasMoreTransactions, isTrue);
      },
    );
  });

  test(
    'after logout the cache empties and the cubit shows nothing (no leftover rows)',
    () async {
      serverOnline();
      cubit.start();
      await eventually(() => cubit.state.summary != null);
      await local.clearAll();
      await eventually(() => cubit.state.summary == null);
      expect(cubit.state.transactions, isEmpty);
    },
  );
}
