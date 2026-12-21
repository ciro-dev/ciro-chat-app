import 'dart:async';

import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/repositories/allowance_repository.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/parent_wallet_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class MockAllowanceRepository extends Mock implements AllowanceRepository {}

void main() {
  const cached = ParentWallet(accountId: 'w1', balance: Money(14000));
  const fresh = ParentWallet(accountId: 'w1', balance: Money(17500));

  late MockAllowanceRepository repository;
  late StreamController<ParentWallet?> cache;
  late ParentWalletCubit cubit;

  setUp(() {
    repository = MockAllowanceRepository();
    cache = StreamController<ParentWallet?>();
    when(() => repository.watchParentWallet()).thenAnswer((_) => cache.stream);
    cubit = ParentWalletCubit(repository);
  });

  tearDown(() async {
    await cubit.close();
    await cache.close();
  });

  test(
    'shows the cached balance first, then the refreshed one (FR-026)',
    () async {
      final refresh = Completer<Either<Failure, ParentWallet>>();
      when(
        () => repository.refreshMyWallet(),
      ).thenAnswer((_) => refresh.future);

      cubit.start();
      cache.add(cached);
      await pumpEventQueue();
      expect(cubit.state.wallet, cached);
      expect(cubit.state.loaded, isTrue);
      expect(cubit.state.refreshing, isTrue);

      // The repository writes the refreshed wallet to the cache, which the cubit follows.
      cache.add(fresh);
      refresh.complete(const Right(fresh));
      await pumpEventQueue();
      expect(cubit.state.wallet, fresh);
      expect(cubit.state.refreshing, isFalse);
      expect(cubit.state.errorCode, isNull);
      verify(() => repository.refreshMyWallet()).called(1);
    },
  );

  test(
    'offline keeps the cached balance and remembers the OFFLINE code (FR-074)',
    () async {
      when(
        () => repository.refreshMyWallet(),
      ).thenAnswer((_) async => Left(ServerFailure('x', code: 'OFFLINE')));
      cubit.start();
      cache.add(cached);
      await pumpEventQueue();
      expect(cubit.state.wallet, cached);
      expect(cubit.state.errorCode, 'OFFLINE');
      expect(cubit.state.refreshing, isFalse);
    },
  );

  test(
    'a money move that updates the cache is followed without another request',
    () async {
      when(
        () => repository.refreshMyWallet(),
      ).thenAnswer((_) async => const Right(cached));
      cubit.start();
      cache.add(cached);
      await pumpEventQueue();
      cache.add(const ParentWallet(accountId: 'w1', balance: Money(4000)));
      await pumpEventQueue();
      expect(cubit.state.wallet?.balance, const Money(4000));
      verify(() => repository.refreshMyWallet()).called(1);
    },
  );

  test('refresh() asks again (resume)', () async {
    when(
      () => repository.refreshMyWallet(),
    ).thenAnswer((_) async => const Right(fresh));
    cubit.start();
    await pumpEventQueue();
    await cubit.refresh();
    verify(() => repository.refreshMyWallet()).called(2);
  });

  test('start is idempotent and close cancels the subscription', () async {
    when(
      () => repository.refreshMyWallet(),
    ).thenAnswer((_) async => const Right(cached));
    cubit.start();
    cubit.start();
    await cubit.close();
    expect(cache.hasListener, isFalse);
  });
}
