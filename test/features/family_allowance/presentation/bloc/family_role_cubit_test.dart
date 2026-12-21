import 'dart:async';

import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/repositories/family_repository.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/family_role_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class MockFamilyRepository extends Mock implements FamilyRepository {}

void main() {
  late MockFamilyRepository repository;
  late StreamController<FamilyState> cache;
  late FamilyRoleCubit cubit;

  setUp(() {
    repository = MockFamilyRepository();
    cache = StreamController<FamilyState>();
    when(() => repository.watchFamilyState()).thenAnswer((_) => cache.stream);
    cubit = FamilyRoleCubit(repository);
  });

  tearDown(() async {
    await cubit.close();
    await cache.close();
  });

  test(
    'emits the cached role first, then the refreshed role from GET /family/me',
    () async {
      final refreshed = Completer<void>();
      when(() => repository.refresh()).thenAnswer((_) async {
        await refreshed.future;
        const fresh = FamilyState(role: FamilyRole.parent);
        cache.add(fresh);
        return const Right(fresh);
      });

      final roles = <FamilyRole>[];
      final sub = cubit.stream.map((s) => s.role).distinct().listen(roles.add);

      cubit.start();
      cache.add(
        const FamilyState(
          role: FamilyRole.child,
          parent: FamilyMember(id: 'p', name: 'Mona'),
        ),
      );
      await pumpEventQueue();
      expect(cubit.state.loaded, isTrue);
      expect(cubit.state.role, FamilyRole.child);
      expect(cubit.state.parent?.name, 'Mona');

      refreshed.complete();
      await pumpEventQueue();
      await sub.cancel();

      expect(roles, [FamilyRole.child, FamilyRole.parent]);
      verify(() => repository.refresh()).called(1);
    },
  );

  test('keeps the cached role when offline and flags it', () async {
    when(() => repository.refresh()).thenAnswer(
      (_) async => const Left(ServerFailure('offline', code: 'OFFLINE')),
    );

    cubit.start();
    cache.add(const FamilyState(role: FamilyRole.parent));
    await pumpEventQueue();

    expect(cubit.state.role, FamilyRole.parent);
    expect(cubit.state.isOffline, isTrue);
  });

  test('a cleared cache (logout) resets the role to none', () async {
    when(
      () => repository.refresh(),
    ).thenAnswer((_) async => const Right(FamilyState.empty));

    cubit.start();
    cache.add(const FamilyState(role: FamilyRole.child));
    await pumpEventQueue();
    expect(cubit.state.role, FamilyRole.child);

    cache.add(FamilyState.empty);
    await pumpEventQueue();
    expect(cubit.state.role, FamilyRole.none);
    expect(cubit.state.parent, isNull);
  });

  test(
    'start twice subscribes once but refreshes again (app resume)',
    () async {
      when(
        () => repository.refresh(),
      ).thenAnswer((_) async => const Right(FamilyState.empty));
      cubit.start();
      cubit.start();
      await pumpEventQueue();
      verify(() => repository.watchFamilyState()).called(1);
      verify(() => repository.refresh()).called(2);
    },
  );
}
