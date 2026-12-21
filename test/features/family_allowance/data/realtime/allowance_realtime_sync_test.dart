import 'package:ciro_chat_app/core/network/socket_service.dart';
import 'package:ciro_chat_app/core/services/watch_session_service.dart';
import 'package:ciro_chat_app/features/family_allowance/data/datasources/allowance_local_data_source.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/allowance_request_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/family_state_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/realtime/allowance_event_bus.dart';
import 'package:ciro_chat_app/features/family_allowance/data/realtime/allowance_realtime_sync.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/allowance_request.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/link_code.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/repositories/allowance_repository.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/repositories/family_repository.dart';
import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../models/models_parsing_test.dart'
    show activityFixture, requestFixture, summaryFixture;

class MockSocketService extends Mock implements SocketService {}

class MockFamilyRepository extends Mock implements FamilyRepository {}

class MockAllowanceRepository extends Mock implements AllowanceRepository {}

class MockWatchSessionService extends Mock implements WatchSessionService {}

typedef Listener = void Function(Map<String, dynamic> data);

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    registerFallbackValue((Map<String, dynamic> _) {});
  });

  late MockSocketService socket;
  late MockFamilyRepository family;
  late MockAllowanceRepository allowance;
  late MockWatchSessionService watch;
  late AllowanceLocalDataSource local;
  late AllowanceEventBus bus;
  late AllowanceRealtimeSync sync;
  final listeners = <String, Listener>{};

  setUp(() async {
    socket = MockSocketService();
    family = MockFamilyRepository();
    allowance = MockAllowanceRepository();
    watch = MockWatchSessionService();
    bus = AllowanceEventBus();
    local = AllowanceLocalDataSource.withOpener(() async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await AllowanceLocalDataSource.createSchema(db);
      return db;
    });
    listeners.clear();

    when(() => socket.addAllowanceUpdatedListener(any())).thenAnswer((i) {
      listeners['updated'] = i.positionalArguments.first as Listener;
    });
    when(() => socket.addAllowanceRequestCreatedListener(any())).thenAnswer((
      i,
    ) {
      listeners['created'] = i.positionalArguments.first as Listener;
    });
    when(() => socket.addAllowanceRequestResolvedListener(any())).thenAnswer((
      i,
    ) {
      listeners['resolved'] = i.positionalArguments.first as Listener;
    });
    when(() => socket.addFamilyLinkClaimedListener(any())).thenAnswer((i) {
      listeners['claimed'] = i.positionalArguments.first as Listener;
    });

    when(
      () => family.refresh(),
    ).thenAnswer((_) async => const Right(FamilyState.empty));
    when(() => watch.attach()).thenAnswer((_) async {});
    when(() => watch.ensureWatchSession()).thenAnswer((_) async {});
    when(() => watch.sendRefreshHint(any(), any())).thenAnswer((_) async {});
    when(() => watch.clear()).thenAnswer((_) async {});

    sync = AllowanceRealtimeSync(socket, local, family, allowance, bus, watch);
  });

  tearDown(() => local.dispose());

  Map<String, dynamic> updatedPayload({
    int rev = 42,
    String reason = 'purchase',
  }) => Map<String, dynamic>.from(<dynamic, dynamic>{
    'childId': 'c1',
    'rev': rev,
    'reason': reason,
    'summary': summaryFixture(rev: rev)..['balanceHalalas'] = rev * 100,
    'transaction': activityFixture(),
  });

  Future<void> eventually(Future<bool> Function() check) async {
    for (var i = 0; i < 100; i++) {
      if (await check()) return;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    fail('condition not met');
  }

  test('start registers all four listeners once; stop removes every one', () {
    sync.start();
    sync.start();
    verify(() => socket.addAllowanceUpdatedListener(any())).called(1);
    verify(() => socket.addAllowanceRequestCreatedListener(any())).called(1);
    verify(() => socket.addAllowanceRequestResolvedListener(any())).called(1);
    verify(() => socket.addFamilyLinkClaimedListener(any())).called(1);

    sync.stop();
    verify(
      () => socket.removeAllowanceUpdatedListener(listeners['updated']!),
    ).called(1);
    verify(
      () => socket.removeAllowanceRequestCreatedListener(listeners['created']!),
    ).called(1);
    verify(
      () =>
          socket.removeAllowanceRequestResolvedListener(listeners['resolved']!),
    ).called(1);
    verify(
      () => socket.removeFamilyLinkClaimedListener(listeners['claimed']!),
    ).called(1);
    expect(sync.isStarted, isFalse);
  });

  test(
    'a socket payload with nested dynamic maps is upserted for a parent',
    () async {
      await local.replaceFamily(
        const FamilyStateModel(role: FamilyRole.parent),
      );
      sync.start();
      listeners['updated']!(updatedPayload());

      await eventually(() async => await local.getChildSummary('c1') != null);
      final summary = await local.getChildSummary('c1');
      expect(summary!.rev, 42);
      expect(summary.pendingRequest?.status, RequestStatus.pending);
      expect((await local.getTransactions('c1')).single.id, 'tx1');
    },
  );

  test('a child role writes the summary into its own view', () async {
    await local.replaceFamily(const FamilyStateModel(role: FamilyRole.child));
    await sync.onAllowanceUpdated(updatedPayload());
    expect((await local.getChildSelf())!.summary!.rev, 42);
    expect(await local.getChildSummary('c1'), isNull);
  });

  test('a stale rev is ignored', () async {
    await local.replaceFamily(const FamilyStateModel(role: FamilyRole.parent));
    await sync.onAllowanceUpdated(updatedPayload(rev: 10));
    await sync.onAllowanceUpdated(updatedPayload(rev: 9));
    final summary = await local.getChildSummary('c1');
    expect(summary!.rev, 10);
    expect(summary.balance, const Money(1000));
  });

  test(
    'settings reason refetches that child for a parent and own settings for a child',
    () async {
      when(
        () => allowance.refreshChildSettings('c1'),
      ).thenAnswer((_) async => Left(ServerFailure('x')));
      when(
        () => allowance.refreshMySettings(),
      ).thenAnswer((_) async => Left(ServerFailure('x')));

      await local.replaceFamily(
        const FamilyStateModel(role: FamilyRole.parent),
      );
      await sync.onAllowanceUpdated(updatedPayload(reason: 'settings'));
      verify(() => allowance.refreshChildSettings('c1')).called(1);

      await local.replaceFamily(const FamilyStateModel(role: FamilyRole.child));
      await sync.onAllowanceUpdated(
        updatedPayload(rev: 43, reason: 'settings'),
      );
      verify(() => allowance.refreshMySettings()).called(1);
    },
  );

  test('linked reason refreshes the family state', () async {
    await local.replaceFamily(const FamilyStateModel(role: FamilyRole.child));
    when(
      () => allowance.refreshMySummary(),
    ).thenAnswer((_) async => Left(ServerFailure('x')));
    when(
      () => allowance.refreshMySettings(),
    ).thenAnswer((_) async => Left(ServerFailure('x')));
    await sync.onAllowanceUpdated(updatedPayload(reason: 'linked'));
    verify(() => family.refresh()).called(1);
    verify(() => allowance.refreshMySummary()).called(1);
  });

  test('request events upsert request rows', () async {
    await sync.onRequestCreated(
      Map<String, dynamic>.from(<dynamic, dynamic>{
        'childId': 'c1',
        'rev': 44,
        'request': requestFixture(),
      }),
    );
    expect((await local.getPendingRequests()).single.id, 'req1');

    await sync.onRequestResolved(
      Map<String, dynamic>.from(<dynamic, dynamic>{
        'childId': 'c1',
        'rev': 45,
        'request': requestFixture(status: 'declined'),
      }),
    );
    expect(await local.getPendingRequests(), isEmpty);
  });

  test('familyLinkClaimed is forwarded on the event bus', () async {
    final claims = <LinkClaim>[];
    final sub = bus.linkClaims.listen(claims.add);
    sync.onFamilyLinkClaimed(
      Map<String, dynamic>.from(<dynamic, dynamic>{
        'child': <dynamic, dynamic>{
          'id': 'c1',
          'name': 'Sara',
          'phoneNumber': '+9665',
        },
        'expiresAt': '2026-11-18T10:10:00.000Z',
      }),
    );
    await pumpEventQueue();
    await sub.cancel();
    expect(claims.single.child.name, 'Sara');
  });

  test('handlePush refreshes the affected child for a parent', () async {
    await local.replaceFamily(const FamilyStateModel(role: FamilyRole.parent));
    when(
      () => allowance.refreshChildSummary('c7'),
    ).thenAnswer((_) async => Left(ServerFailure('x')));
    await sync.handlePush({'type': 'allowance.purchase', 'childId': 'c7'});
    verify(() => allowance.refreshChildSummary('c7')).called(1);
  });

  group('watch session (US4, research R8)', () {
    test(
      'start attaches the watch bridge and, once the family loads as child, mints the watch session',
      () async {
        when(() => family.refresh()).thenAnswer((_) async {
          await local.replaceFamily(
            const FamilyStateModel(role: FamilyRole.child),
          );
          return const Right(FamilyState.empty);
        });
        sync.start();
        verify(() => watch.attach()).called(1);
        await eventually(() async {
          try {
            verify(() => watch.ensureWatchSession()).called(1);
            return true;
          } catch (_) {
            return false;
          }
        });
      },
    );

    test('a parent never mints a watch session on start', () async {
      when(() => family.refresh()).thenAnswer((_) async {
        await local.replaceFamily(
          const FamilyStateModel(role: FamilyRole.parent),
        );
        return const Right(FamilyState.empty);
      });
      sync.start();
      await pumpEventQueue();
      verifyNever(() => watch.ensureWatchSession());
    });

    test('stop detaches the watch bridge', () {
      sync.start();
      sync.stop();
      verify(() => watch.detach()).called(1);
    });

    test(
      'every child summary update sends the watch an optional refresh hint',
      () async {
        await local.replaceFamily(
          const FamilyStateModel(role: FamilyRole.child),
        );
        await sync.onAllowanceUpdated(updatedPayload(rev: 50));
        verify(() => watch.sendRefreshHint('c1', 50)).called(1);
      },
    );

    test('a parent’s update sends no watch hint', () async {
      await local.replaceFamily(
        const FamilyStateModel(role: FamilyRole.parent),
      );
      await sync.onAllowanceUpdated(updatedPayload());
      verifyNever(() => watch.sendRefreshHint(any(), any()));
    });

    test('linked mints the watch session once the role is child', () async {
      when(() => family.refresh()).thenAnswer((_) async {
        await local.replaceFamily(
          const FamilyStateModel(role: FamilyRole.child),
        );
        return const Right(FamilyState.empty);
      });
      when(
        () => allowance.refreshMySummary(),
      ).thenAnswer((_) async => Left(ServerFailure('x')));
      when(
        () => allowance.refreshMySettings(),
      ).thenAnswer((_) async => Left(ServerFailure('x')));
      await local.replaceFamily(const FamilyStateModel(role: FamilyRole.child));
      await sync.onAllowanceUpdated(updatedPayload(reason: 'linked'));
      verify(() => watch.ensureWatchSession()).called(1);
    });
  });

  group('unlinked (US8-2)', () {
    Future<void> seedChild() async {
      await sync.onAllowanceUpdated(updatedPayload());
      await local.upsertRequests([
        AllowanceRequestModel.fromJson(
          Map<String, dynamic>.from(requestFixture()),
        ),
      ]);
    }

    test(
      'on unlinked a child clears child_self, becomes role none and clears the watch',
      () async {
        await local.replaceFamily(
          const FamilyStateModel(role: FamilyRole.child),
        );
        await seedChild();
        expect(await local.getChildSelf(), isNotNull);
        expect(await local.getTransactions('c1'), isNotEmpty);

        await sync.onAllowanceUpdated(
          Map<String, dynamic>.from(<dynamic, dynamic>{
            'childId': 'c1',
            'rev': 60,
            'reason': 'unlinked',
            'summary': null,
          }),
        );

        expect(await local.getChildSelf(), isNull);
        expect((await local.getFamilyState()).role, FamilyRole.none);
        expect(await local.getTransactions('c1'), isEmpty);
        verify(() => watch.clear()).called(1);
      },
    );

    test(
      'the role change reaches the cache stream, so the wallet switches back at once',
      () async {
        await local.replaceFamily(
          const FamilyStateModel(role: FamilyRole.child),
        );
        await seedChild();
        final roles = <FamilyRole>[];
        final sub = local.watchFamilyState().listen((s) => roles.add(s.role));
        await eventually(() async => roles.isNotEmpty);

        await sync.onUnlinked('c1', FamilyRole.child);
        await eventually(() async => roles.last == FamilyRole.none);
        await sub.cancel();
      },
    );

    test(
      'on unlinked a parent removes the child’s row, transactions and requests',
      () async {
        await local.replaceFamily(
          const FamilyStateModel(role: FamilyRole.parent),
        );
        await seedChild();
        expect(await local.getChildSummary('c1'), isNotNull);
        expect(await local.getPendingRequests(), isNotEmpty);

        await sync.onUnlinked('c1', FamilyRole.parent);

        expect(await local.getChildSummary('c1'), isNull);
        expect(await local.getTransactions('c1'), isEmpty);
        expect(await local.getPendingRequests(), isEmpty);
        verifyNever(() => watch.clear());
      },
    );

    test(
      'it asks the server for the real role afterwards (a parent may keep other children)',
      () async {
        await local.replaceFamily(
          const FamilyStateModel(role: FamilyRole.parent),
        );
        await sync.onUnlinked('c1', FamilyRole.parent);
        verify(() => family.refresh()).called(1);
      },
    );
  });

  group('request events keep the summaries fresh', () {
    test(
      'a new request refreshes that child’s summary for a parent (pending badge)',
      () async {
        await local.replaceFamily(
          const FamilyStateModel(role: FamilyRole.parent),
        );
        when(
          () => allowance.refreshChildSummary('c1'),
        ).thenAnswer((_) async => Left(ServerFailure('x')));
        await sync.onRequestCreated(
          Map<String, dynamic>.from(<dynamic, dynamic>{
            'childId': 'c1',
            'rev': 44,
            'request': requestFixture(),
          }),
        );
        verify(() => allowance.refreshChildSummary('c1')).called(1);
      },
    );

    test(
      'a declined / expired / cancelled request refreshes the child’s own summary',
      () async {
        await local.replaceFamily(
          const FamilyStateModel(role: FamilyRole.child),
        );
        when(
          () => allowance.refreshMySummary(),
        ).thenAnswer((_) async => Left(ServerFailure('x')));
        await sync.onRequestResolved(
          Map<String, dynamic>.from(<dynamic, dynamic>{
            'childId': 'c1',
            'rev': 45,
            'request': requestFixture(status: 'declined'),
          }),
        );
        verify(() => allowance.refreshMySummary()).called(1);
      },
    );

    test(
      'an approval does not refetch: allowanceUpdated{request_approved} carries the summary',
      () async {
        await local.replaceFamily(
          const FamilyStateModel(role: FamilyRole.child),
        );
        await sync.onRequestResolved(
          Map<String, dynamic>.from(<dynamic, dynamic>{
            'childId': 'c1',
            'rev': 45,
            'request': requestFixture(status: 'approved'),
          }),
        );
        verifyNever(() => allowance.refreshMySummary());
      },
    );
  });
}
