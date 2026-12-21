import 'dart:async';

import 'package:ciro_chat_app/features/family_allowance/data/datasources/allowance_local_data_source.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/activity_item_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/allowance_request_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/allowance_settings_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/child_list_item_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/child_summary_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/family_state_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/wallet_balance_model.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/activity_item.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/allowance_request.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/child_summary.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/spending_category.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

ChildSummaryModel summary(
  String childId, {
  required int rev,
  int balance = 1000,
}) => ChildSummaryModel(
  childId: childId,
  childName: 'Kid $childId',
  rev: rev,
  balance: Money(balance),
  spentToday: Money.zero,
  effectiveDailyLimit: const Money(5000),
  availableToday: Money(balance),
  spentThisMonth: Money.zero,
  allowancePaidThisMonth: Money.zero,
  leftThisMonth: Money.zero,
  cardStatus: CardStatus.active,
  limits: AllowanceLimits.empty,
  updatedAt: DateTime.utc(2026, 11, 18),
);

ChildListItemModel item(String childId, {int rev = 1}) => ChildListItemModel(
  childId: childId,
  name: 'Kid $childId',
  rev: rev,
  balance: Money.zero,
  spentToday: Money.zero,
  cardStatus: CardStatus.active,
  hasPendingRequest: false,
);

ActivityItemModel tx(
  String id,
  String childId, {
  int amount = 100,
  int minute = 0,
}) => ActivityItemModel(
  id: id,
  childId: childId,
  occurredAt: DateTime.utc(2026, 11, 18, 9, minute),
  kind: ActivityKind.purchase,
  direction: MoneyDirection.outgoing,
  amount: Money(amount),
);

AllowanceRequestModel request(
  String id,
  String childId,
  RequestStatus status,
) => AllowanceRequestModel(
  id: id,
  childId: childId,
  childName: 'Kid',
  amount: const Money(500),
  reason: RequestReason.food,
  source: RequestSource.phone,
  status: status,
  createdAt: DateTime.utc(2026, 11, 18),
  expiresAt: DateTime.utc(2026, 11, 19),
);

void main() {
  setUpAll(sqfliteFfiInit);

  late AllowanceLocalDataSource ds;

  setUp(() {
    ds = AllowanceLocalDataSource.withOpener(() async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await AllowanceLocalDataSource.createSchema(db);
      return db;
    });
  });

  tearDown(() => ds.dispose());

  test(
    'rev guard drops a stale summary and accepts newer or equal revs',
    () async {
      expect(
        await ds.upsertChildSummary(summary('c1', rev: 5, balance: 500)),
        isTrue,
      );
      expect(
        await ds.upsertChildSummary(summary('c1', rev: 4, balance: 400)),
        isFalse,
      );
      expect((await ds.getChildSummary('c1'))!.balance, const Money(500));

      expect(
        await ds.upsertChildSummary(summary('c1', rev: 5, balance: 550)),
        isTrue,
      );
      expect(
        await ds.upsertChildSummary(summary('c1', rev: 6, balance: 600)),
        isTrue,
      );
      expect((await ds.getChildSummary('c1'))!.balance, const Money(600));

      final children = await ds.getChildren();
      expect(children.single.balance, const Money(600));
      expect(children.single.rev, 6);
    },
  );

  test('rev guard also protects the child self view', () async {
    await ds.upsertChildSelfSummary(summary('c1', rev: 3, balance: 300));
    expect(
      await ds.upsertChildSelfSummary(summary('c1', rev: 2, balance: 200)),
      isFalse,
    );
    final self = await ds.getChildSelf();
    expect(self!.summary!.balance, const Money(300));
    expect(self.syncedAt, isNotNull);
  });

  test('transactions dedupe by server id and come back newest first', () async {
    await ds.upsertTransactions([
      tx('t1', 'c1', minute: 1),
      tx('t2', 'c1', minute: 2),
    ]);
    await ds.upsertTransactions([tx('t1', 'c1', amount: 999, minute: 1)]);
    final rows = await ds.getTransactions('c1');
    expect(rows.map((t) => t.id), ['t2', 't1']);
    expect(rows.last.amount, const Money(999));
  });

  test('a resolved request never goes back to pending', () async {
    await ds.upsertRequests([request('r1', 'c1', RequestStatus.declined)]);
    await ds.upsertRequests([request('r1', 'c1', RequestStatus.pending)]);
    expect(await ds.getPendingRequests(), isEmpty);
  });

  test('streams emit the current value and then after each upsert', () async {
    final emissions = <ChildSummary?>[];
    final sub = ds.watchChildSummary('c1').listen(emissions.add);
    await pumpEventQueue();
    await ds.upsertChildSummary(summary('c1', rev: 1));
    await pumpEventQueue();
    await ds.upsertChildSummary(summary('c1', rev: 2));
    await pumpEventQueue();
    await sub.cancel();

    expect(emissions.first, isNull);
    expect(emissions.whereType<ChildSummary>().map((s) => s.rev), [1, 2]);
  });

  test(
    'replaceFamily stores the role and removes children that are gone',
    () async {
      await ds.replaceFamily(
        FamilyStateModel(
          role: FamilyRole.parent,
          children: [item('c1'), item('c2')],
        ),
      );
      await ds.upsertTransactions([tx('t1', 'c2')]);
      await ds.replaceFamily(
        FamilyStateModel(role: FamilyRole.parent, children: [item('c1')]),
      );

      final state = await ds.getFamilyState();
      expect(state.role, FamilyRole.parent);
      expect(state.children.map((c) => c.childId), ['c1']);
      expect(await ds.getTransactions('c2'), isEmpty);
    },
  );

  test('clearAll empties every table', () async {
    await ds.replaceFamily(
      FamilyStateModel(role: FamilyRole.parent, children: [item('c1')]),
    );
    await ds.upsertParentWallet(
      const WalletBalanceModel(accountId: 'a1', balance: Money(100)),
    );
    await ds.upsertChildSummary(summary('c1', rev: 1));
    await ds.upsertSettings(
      const AllowanceSettingsModel(
        childId: 'c1',
        monthlyAmount: Money(100),
        payoutDay: 1,
        dailyLimit: Money(100),
        perPurchaseMax: Money(100),
        blockedCategories: [SpendingCategory.gaming],
        purchaseNotifications: true,
      ),
    );
    await ds.upsertTransactions([tx('t1', 'c1')]);
    await ds.upsertRequests([request('r1', 'c1', RequestStatus.pending)]);
    await ds.upsertChildSelfSummary(summary('c9', rev: 1));

    await ds.clearAll();

    expect((await ds.getFamilyState()).role, FamilyRole.none);
    expect(await ds.getChildren(), isEmpty);
    expect(await ds.getParentWallet(), isNull);
    expect(await ds.getChildSummary('c1'), isNull);
    expect(await ds.getSettings('c1'), isNull);
    expect(await ds.getTransactions('c1'), isEmpty);
    expect(await ds.getPendingRequests(), isEmpty);
    expect(await ds.getChildSelf(), isNull);
  });

  test(
    'after clearAll every stream emits its empty value and later upserts still emit',
    () async {
      await ds.replaceFamily(
        FamilyStateModel(role: FamilyRole.parent, children: [item('c1')]),
      );
      await ds.upsertParentWallet(
        const WalletBalanceModel(accountId: 'a1', balance: Money(100)),
      );

      final roles = <FamilyRole>[];
      final wallets = <ParentWallet?>[];
      final children = <int>[];
      final subs = <StreamSubscription<dynamic>>[
        ds.watchFamilyState().listen((s) => roles.add(s.role)),
        ds.watchParentWallet().listen(wallets.add),
        ds.watchChildren().listen((c) => children.add(c.length)),
      ];
      await pumpEventQueue();

      await ds.clearAll();
      await pumpEventQueue();
      expect(roles.last, FamilyRole.none);
      expect(wallets.last, isNull);
      expect(children.last, 0);

      await ds.replaceFamily(
        FamilyStateModel(
          role: FamilyRole.child,
          parent: const FamilyMember(id: 'p', name: 'P'),
        ),
      );
      await ds.upsertParentWallet(
        const WalletBalanceModel(accountId: 'a2', balance: Money(7)),
      );
      await pumpEventQueue();
      expect(roles.last, FamilyRole.child);
      expect(wallets.last?.balance, const Money(7));

      for (final s in subs) {
        await s.cancel();
      }
    },
  );
}
