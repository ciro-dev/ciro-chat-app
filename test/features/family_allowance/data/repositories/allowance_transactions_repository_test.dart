import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/features/family_allowance/data/datasources/allowance_api.dart';
import 'package:ciro_chat_app/features/family_allowance/data/datasources/allowance_local_data_source.dart';
import 'package:ciro_chat_app/features/family_allowance/data/datasources/allowance_remote_data_source.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/activity_item_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/activity_page_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/child_summary_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/repositories/allowance_repository_impl.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/activity_item.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/child_summary.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockRemote extends Mock implements AllowanceRemoteDataSource {}

ActivityItemModel row(String id, int minute, {String childId = 'c1'}) =>
    ActivityItemModel(
      id: id,
      childId: childId,
      occurredAt: DateTime.utc(2026, 11, 18, 10, minute),
      kind: ActivityKind.purchase,
      direction: MoneyDirection.outgoing,
      amount: const Money(100),
    );

ChildSummaryModel summary() => ChildSummaryModel(
  childId: 'c1',
  childName: 'Sara',
  rev: 1,
  balance: Money.zero,
  spentToday: Money.zero,
  effectiveDailyLimit: Money.zero,
  availableToday: Money.zero,
  spentThisMonth: Money.zero,
  allowancePaidThisMonth: Money.zero,
  leftThisMonth: Money.zero,
  cardStatus: CardStatus.active,
  limits: AllowanceLimits.empty,
  updatedAt: DateTime.utc(2026, 11, 18),
);

void main() {
  setUpAll(sqfliteFfiInit);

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

  test(
    'the child’s own page is cached under their id and read back newest first',
    () async {
      await local.upsertChildSelfSummary(summary());
      when(
        () => remote.getMyTransactions(
          childId: 'c1',
          cursor: null,
          limit: any(named: 'limit'),
        ),
      ).thenAnswer(
        (_) async => ActivityPageModel(
          items: [row('a', 5), row('b', 9)],
          nextCursor: 'cur',
        ),
      );

      final page = (await repository.fetchMyTransactions()).getOrElse(
        (_) => const ActivityPageModel(items: []),
      );

      expect(page.nextCursor, 'cur');
      expect(page.hasMore, isTrue);
      final cached = await repository.watchTransactions('c1').first;
      expect(cached.map((t) => t.id), ['b', 'a']);
    },
  );

  test(
    'with an empty cache the child id comes from the summary, so the first load still works',
    () async {
      when(() => remote.getMySummary()).thenAnswer((_) async => summary());
      when(
        () => remote.getMyTransactions(
          childId: 'c1',
          cursor: null,
          limit: any(named: 'limit'),
        ),
      ).thenAnswer((_) async => ActivityPageModel(items: [row('a', 1)]));
      await repository.fetchMyTransactions();
      expect((await local.getTransactions('c1')).single.id, 'a');
    },
  );

  test(
    'the next page is fetched by cursor and merged; a repeated row is stored once',
    () async {
      await local.upsertChildSelfSummary(summary());
      when(
        () => remote.getMyTransactions(
          childId: 'c1',
          cursor: 'cur1',
          limit: any(named: 'limit'),
        ),
      ).thenAnswer(
        (_) async => ActivityPageModel(items: [row('a', 5), row('older', 1)]),
      );
      await local.upsertTransactions([row('a', 5), row('b', 9)]);

      await repository.fetchMyTransactions(cursor: 'cur1');

      expect((await local.getTransactions('c1')).map((t) => t.id), [
        'b',
        'a',
        'older',
      ]);
    },
  );

  test('a parent loads one child’s list into that child’s cache', () async {
    when(
      () => remote.getChildTransactions(
        'c7',
        cursor: null,
        limit: any(named: 'limit'),
      ),
    ).thenAnswer(
      (_) async => ActivityPageModel(items: [row('x', 3, childId: 'c7')]),
    );
    await repository.fetchChildTransactions('c7');
    expect((await local.getTransactions('c7')).single.id, 'x');
    expect(await local.getTransactions('c1'), isEmpty);
  });

  test('offline returns the failure and keeps what was cached', () async {
    await local.upsertChildSelfSummary(summary());
    await local.upsertTransactions([row('kept', 2)]);
    when(
      () => remote.getMyTransactions(
        childId: any(named: 'childId'),
        cursor: any(named: 'cursor'),
        limit: any(named: 'limit'),
      ),
    ).thenThrow(AllowanceApiException(ServerFailure('x', code: 'OFFLINE')));
    final result = await repository.fetchMyTransactions();
    expect(
      result.fold((f) => (f as ServerFailure).code, (_) => null),
      'OFFLINE',
    );
    expect((await local.getTransactions('c1')).single.id, 'kept');
  });
}
