import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/features/family_allowance/data/datasources/allowance_api.dart';
import 'package:ciro_chat_app/features/family_allowance/data/datasources/allowance_local_data_source.dart';
import 'package:ciro_chat_app/features/family_allowance/data/datasources/family_remote_data_source.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/child_list_item_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/family_state_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/realtime/allowance_event_bus.dart';
import 'package:ciro_chat_app/features/family_allowance/data/repositories/family_repository_impl.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/child_summary.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockFamilyRemote extends Mock implements FamilyRemoteDataSource {}

ChildListItemModel child(String id) => ChildListItemModel(
  childId: id,
  name: 'Kid $id',
  rev: 1,
  balance: const Money(4550),
  spentToday: Money.zero,
  cardStatus: CardStatus.active,
  hasPendingRequest: false,
);

void main() {
  setUpAll(sqfliteFfiInit);

  late AllowanceLocalDataSource local;
  late MockFamilyRemote remote;
  late FamilyRepositoryImpl repository;

  setUp(() {
    local = AllowanceLocalDataSource.withOpener(() async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await AllowanceLocalDataSource.createSchema(db);
      return db;
    });
    remote = MockFamilyRemote();
    repository = FamilyRepositoryImpl(remote, local, AllowanceEventBus());
  });

  tearDown(() => local.dispose());

  test(
    'unlinkChild returns the balance that went back, removes the child from the cache and refreshes the role',
    () async {
      await local.replaceFamily(
        FamilyStateModel(role: FamilyRole.parent, children: [child('c1')]),
      );
      when(
        () => remote.unlinkChild('c1'),
      ).thenAnswer((_) async => const Money(4550));
      when(() => remote.getMe()).thenAnswer(
        (_) async => FamilyStateModel(
          role: FamilyRole.none,
          syncedAt: DateTime.utc(2026),
        ),
      );

      final result = await repository.unlinkChild('c1');

      expect(result.getOrElse((_) => Money.zero), const Money(4550));
      expect(await local.getChildren(), isEmpty);
      expect((await local.getFamilyState()).role, FamilyRole.none);
    },
  );

  test(
    'offline is online-only: nothing is removed locally and nothing is queued',
    () async {
      await local.replaceFamily(
        FamilyStateModel(role: FamilyRole.parent, children: [child('c1')]),
      );
      when(
        () => remote.unlinkChild('c1'),
      ).thenThrow(AllowanceApiException(ServerFailure('x', code: 'OFFLINE')));

      final result = await repository.unlinkChild('c1');

      expect(
        result.fold((f) => (f as ServerFailure).code, (_) => null),
        'OFFLINE',
      );
      expect((await local.getChildren()).map((c) => c.childId), ['c1']);
      verify(() => remote.unlinkChild('c1')).called(1);
      verifyNever(() => remote.getMe());
    },
  );

  test(
    'a parent who keeps other children stays a parent after one unlink',
    () async {
      await local.replaceFamily(
        FamilyStateModel(
          role: FamilyRole.parent,
          children: [child('c1'), child('c2')],
        ),
      );
      when(() => remote.unlinkChild('c1')).thenAnswer((_) async => Money.zero);
      when(() => remote.getMe()).thenAnswer(
        (_) async => FamilyStateModel(
          role: FamilyRole.parent,
          children: [child('c2')],
          syncedAt: DateTime.utc(2026),
        ),
      );
      await repository.unlinkChild('c1');
      expect((await local.getFamilyState()).role, FamilyRole.parent);
      expect((await local.getChildren()).map((c) => c.childId), ['c2']);
    },
  );
}
