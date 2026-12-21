import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/features/family_allowance/data/datasources/allowance_api.dart';
import 'package:ciro_chat_app/features/family_allowance/data/datasources/allowance_local_data_source.dart';
import 'package:ciro_chat_app/features/family_allowance/data/datasources/allowance_remote_data_source.dart';
import 'package:ciro_chat_app/features/family_allowance/data/datasources/allowance_requests_remote_data_source.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/allowance_request_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/child_summary_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/request_models.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/wallet_balance_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/repositories/allowance_requests_repository_impl.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/allowance_request.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/child_summary.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockRequestsRemote extends Mock
    implements AllowanceRequestsRemoteDataSource {}

class MockAllowanceRemote extends Mock implements AllowanceRemoteDataSource {}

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
  parentUserId: 'p1',
  amount: Money(halalas),
  reason: RequestReason.food,
  source: RequestSource.watch,
  status: status,
  approvedAmount: approved == null ? null : Money(approved),
  parentNote: note,
  createdAt: DateTime.utc(2026, 11, 18, 9),
  expiresAt: DateTime.utc(2026, 11, 19, 9),
);

ChildSummaryModel summary({int rev = 5, int balance = 5000}) =>
    ChildSummaryModel(
      childId: 'c1',
      childName: 'Sara',
      rev: rev,
      balance: Money(balance),
      spentToday: Money.zero,
      effectiveDailyLimit: const Money(9000),
      availableToday: Money(balance),
      spentThisMonth: Money.zero,
      allowancePaidThisMonth: Money.zero,
      leftThisMonth: Money.zero,
      cardStatus: CardStatus.active,
      limits: AllowanceLimits.empty,
      updatedAt: DateTime.utc(2026, 11, 18),
    );

AllowanceApiException conflict(
  String code,
  String key,
  AllowanceRequestModel current,
) => AllowanceApiException(
  ServerFailure(
    'x',
    code: code,
    statusCode: 409,
    data: {key: current.toJson()},
  ),
);

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    registerFallbackValue(Money.zero);
    registerFallbackValue(RequestReason.food);
    registerFallbackValue(RequestSource.phone);
  });

  late AllowanceLocalDataSource local;
  late MockRequestsRemote remote;
  late MockAllowanceRemote allowanceRemote;
  late AllowanceRequestsRepositoryImpl repository;

  setUp(() {
    local = AllowanceLocalDataSource.withOpener(() async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await AllowanceLocalDataSource.createSchema(db);
      return db;
    });
    remote = MockRequestsRemote();
    allowanceRemote = MockAllowanceRemote();
    repository = AllowanceRequestsRepositoryImpl(
      remote,
      allowanceRemote,
      local,
    );
  });

  tearDown(() => local.dispose());

  group('create (child)', () {
    test('caches the new request', () async {
      when(
        () => remote.create(
          const Money(5000),
          RequestReason.food,
          RequestSource.phone,
        ),
      ).thenAnswer((_) async => request());
      final result = await repository.create(
        const Money(5000),
        RequestReason.food,
        RequestSource.phone,
      );
      expect(result.isRight(), isTrue);
      expect((await local.getPendingRequests()).single.id, 'r1');
    });

    test(
      'REQUEST_ALREADY_PENDING: the pending request from the 409 body is cached and the failure keeps it',
      () async {
        when(() => remote.create(any(), any(), any())).thenThrow(
          conflict(
            'REQUEST_ALREADY_PENDING',
            'pending',
            request(id: 'waiting'),
          ),
        );
        final result = await repository.create(
          const Money(1000),
          RequestReason.food,
          RequestSource.phone,
        );

        final failure = result.fold(
          (f) => f as ServerFailure,
          (_) => fail('expected a failure'),
        );
        expect(failure.code, 'REQUEST_ALREADY_PENDING');
        expect(requestFromFailureData(failure.data, 'pending')!.id, 'waiting');
        expect((await local.getPendingRequests()).single.id, 'waiting');
      },
    );

    test(
      'offline fails with OFFLINE and caches nothing: it is never queued',
      () async {
        when(
          () => remote.create(any(), any(), any()),
        ).thenThrow(AllowanceApiException(ServerFailure('x', code: 'OFFLINE')));
        final result = await repository.create(
          const Money(1000),
          RequestReason.food,
          RequestSource.phone,
        );
        expect(
          result.fold((f) => (f as ServerFailure).code, (_) => null),
          'OFFLINE',
        );
        expect(await local.getPendingRequests(), isEmpty);
        verify(() => remote.create(any(), any(), any())).called(1);
      },
    );
  });

  group('cancel (child)', () {
    test(
      'caches the cancelled request, so it leaves the pending list',
      () async {
        await local.upsertRequests([request()]);
        when(
          () => remote.cancel('r1'),
        ).thenAnswer((_) async => request(status: RequestStatus.cancelled));
        await repository.cancel('r1');
        expect(await local.getPendingRequests(), isEmpty);
        expect((await local.getRequest('r1'))!.status, RequestStatus.cancelled);
      },
    );

    test(
      'REQUEST_ALREADY_RESOLVED caches the current state from the 409 body',
      () async {
        await local.upsertRequests([request()]);
        when(() => remote.cancel('r1')).thenThrow(
          conflict(
            'REQUEST_ALREADY_RESOLVED',
            'request',
            request(status: RequestStatus.approved, approved: 5000),
          ),
        );
        final result = await repository.cancel('r1');
        expect(result.isLeft(), isTrue);
        expect((await local.getRequest('r1'))!.status, RequestStatus.approved);
      },
    );
  });

  group('refreshForParent', () {
    test(
      'a complete first pending page drops cached pending rows the server no longer lists',
      () async {
        await local.upsertRequests([request(id: 'gone'), request(id: 'still')]);
        when(
          () => remote.listForParent(pending: true, cursor: null),
        ).thenAnswer(
          (_) async => RequestPageModel(items: [request(id: 'still')]),
        );
        await repository.refreshForParent(pending: true);
        expect((await local.getPendingRequests()).map((r) => r.id), ['still']);
      },
    );

    test(
      'a page with more to come does not prune (it may be incomplete)',
      () async {
        await local.upsertRequests([request(id: 'older')]);
        when(
          () => remote.listForParent(pending: true, cursor: null),
        ).thenAnswer(
          (_) async => RequestPageModel(
            items: [request(id: 'newer')],
            nextCursor: 'c1',
          ),
        );
        await repository.refreshForParent(pending: true);
        expect((await local.getPendingRequests()).map((r) => r.id).toSet(), {
          'older',
          'newer',
        });
      },
    );

    test('the answered list never prunes pending rows', () async {
      await local.upsertRequests([request(id: 'p')]);
      when(() => remote.listForParent(pending: false, cursor: null)).thenAnswer(
        (_) async => RequestPageModel(
          items: [request(id: 'done', status: RequestStatus.declined)],
        ),
      );
      await repository.refreshForParent(pending: false);
      expect((await local.getPendingRequests()).map((r) => r.id), ['p']);
      expect((await local.getRequest('done'))!.status, RequestStatus.declined);
    });

    test(
      'a stale "pending" never undoes an answer already in the cache (state only moves forward)',
      () async {
        await local.upsertRequests([
          request(status: RequestStatus.approved, approved: 5000),
        ]);
        await local.upsertRequests([request()]);
        expect((await local.getRequest('r1'))!.status, RequestStatus.approved);
      },
    );
  });

  group('approve (parent)', () {
    test(
      'caches the answer and the new child figures, and refreshes the parent wallet',
      () async {
        await local.upsertRequests([request()]);
        when(
          () => remote.approve('r1', const Money(2000), note: 'Lunch'),
        ).thenAnswer(
          (_) async => ApproveResultModel(
            request: request(
              status: RequestStatus.partiallyApproved,
              approved: 2000,
              note: 'Lunch',
            ),
            summary: summary(balance: 2000),
          ),
        );
        when(() => allowanceRemote.getMyWallet()).thenAnswer(
          (_) async =>
              WalletBalanceModel(accountId: 'w1', balance: const Money(18000)),
        );

        final result = await repository.approve(
          'r1',
          const Money(2000),
          note: 'Lunch',
        );

        expect(result.isRight(), isTrue);
        expect(await local.getPendingRequests(), isEmpty);
        expect((await local.getRequest('r1'))!.parentNote, 'Lunch');
        expect((await local.getChildSummary('c1'))!.balance, const Money(2000));
        expect((await local.getParentWallet())!.balance, const Money(18000));
      },
    );

    test('a failing wallet refresh never fails the approval', () async {
      when(
        () => remote.approve(any(), any(), note: any(named: 'note')),
      ).thenAnswer(
        (_) async => ApproveResultModel(
          request: request(status: RequestStatus.approved, approved: 5000),
          summary: summary(),
        ),
      );
      when(
        () => allowanceRemote.getMyWallet(),
      ).thenThrow(AllowanceApiException(ServerFailure('x', code: 'OFFLINE')));
      expect(
        (await repository.approve('r1', const Money(5000))).isRight(),
        isTrue,
      );
    });

    test(
      'REQUEST_ALREADY_RESOLVED caches the current request; INSUFFICIENT_FUNDS keeps it pending',
      () async {
        await local.upsertRequests([request()]);
        when(
          () => remote.approve(any(), any(), note: any(named: 'note')),
        ).thenThrow(
          AllowanceApiException(
            ServerFailure('x', code: 'INSUFFICIENT_FUNDS', statusCode: 409),
          ),
        );
        final poor = await repository.approve('r1', const Money(5000));
        expect(
          poor.fold((f) => (f as ServerFailure).code, (_) => null),
          'INSUFFICIENT_FUNDS',
        );
        expect((await local.getRequest('r1'))!.status, RequestStatus.pending);

        when(
          () => remote.approve(any(), any(), note: any(named: 'note')),
        ).thenThrow(
          conflict(
            'REQUEST_ALREADY_RESOLVED',
            'request',
            request(status: RequestStatus.declined, note: 'No'),
          ),
        );
        await repository.approve('r1', const Money(5000));
        expect((await local.getRequest('r1'))!.status, RequestStatus.declined);
      },
    );
  });

  group('decline (parent)', () {
    test(
      'caches the decline and refreshes that child so the pending badge goes',
      () async {
        await local.upsertRequests([request()]);
        when(() => remote.decline('r1', note: 'Not today')).thenAnswer(
          (_) async =>
              request(status: RequestStatus.declined, note: 'Not today'),
        );
        when(
          () => allowanceRemote.getChildSummary('c1'),
        ).thenAnswer((_) async => summary());
        await repository.decline('r1', note: 'Not today');
        expect(await local.getPendingRequests(), isEmpty);
        expect((await local.getChildSummary('c1'))!.rev, 5);
        verify(() => allowanceRemote.getChildSummary('c1')).called(1);
      },
    );
  });

  test('getCachedRequest reads one request by id, or null', () async {
    await local.upsertRequests([request()]);
    expect(
      (await repository.getCachedRequest('r1'))!.amount,
      const Money(5000),
    );
    expect(await repository.getCachedRequest('nope'), isNull);
  });

  test('watchMyRequests follows the signed-in child only', () async {
    await local.upsertChildSelfSummary(summary());
    await local.upsertRequests([
      request(),
      request(id: 'other-child').copyForChild('c2'),
    ]);
    final mine = await repository.watchMyRequests().first;
    expect(mine.map((r) => r.id), ['r1']);
  });
}

extension on AllowanceRequestModel {
  AllowanceRequestModel copyForChild(String childId) => AllowanceRequestModel(
    id: id,
    childId: childId,
    childName: childName,
    amount: amount,
    reason: reason,
    source: source,
    status: status,
    createdAt: createdAt,
    expiresAt: expiresAt,
  );
}
