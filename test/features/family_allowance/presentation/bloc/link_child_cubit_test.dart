import 'dart:async';

import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/child_summary.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/link_code.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/repositories/family_repository.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/link_child_cubit.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class MockFamilyRepository extends Mock implements FamilyRepository {}

void main() {
  final start = DateTime.utc(2026, 11, 18, 10);
  const child = FamilyMember(id: 'c1', name: 'Sara', phone: '+966500000000');
  const linked = ChildListItem(
    childId: 'c1',
    name: 'Sara',
    rev: 1,
    balance: Money.zero,
    spentToday: Money.zero,
    cardStatus: CardStatus.active,
    hasPendingRequest: false,
  );

  late MockFamilyRepository repository;
  late StreamController<LinkClaim> claims;

  LinkCode code({Duration ttl = const Duration(minutes: 10)}) => LinkCode(
    code: 'abc',
    qrPayload: 'cirochat://family/link?c=abc',
    expiresAt: start.add(ttl),
  );

  setUp(() {
    repository = MockFamilyRepository();
    claims = StreamController<LinkClaim>.broadcast();
    when(() => repository.watchLinkClaims()).thenAnswer((_) => claims.stream);
    when(
      () => repository.createLinkCode(),
    ).thenAnswer((_) async => Right(code()));
    when(
      () => repository.cancelLinkCode(),
    ).thenAnswer((_) async => const Right(unit));
  });

  tearDown(() => claims.close());

  LinkChildCubit build(FakeAsync async) =>
      LinkChildCubit(repository, clock: () => start.add(async.elapsed));

  test('issues a code and counts down', () {
    fakeAsync((async) {
      final cubit = build(async);
      cubit.start();
      async.flushMicrotasks();
      expect(cubit.state.status, LinkChildStatus.showingCode);
      expect(cubit.state.code?.qrPayload, 'cirochat://family/link?c=abc');
      expect(cubit.state.remaining, const Duration(minutes: 10));

      async.elapse(const Duration(seconds: 61));
      expect(cubit.state.remaining, const Duration(minutes: 8, seconds: 59));
      cubit.close();
      async.flushMicrotasks();
    });
  });

  test(
    'a claim event moves to the confirm step with the child name and phone',
    () {
      fakeAsync((async) {
        final cubit = build(async);
        cubit.start();
        async.flushMicrotasks();
        claims.add(const LinkClaim(child: child));
        async.flushMicrotasks();
        expect(cubit.state.status, LinkChildStatus.claimed);
        expect(cubit.state.child, child);
        cubit.close();
        async.flushMicrotasks();
      });
    },
  );

  test('reaching zero expires the code', () {
    fakeAsync((async) {
      final cubit = build(async);
      cubit.start();
      async.flushMicrotasks();
      async.elapse(const Duration(minutes: 10, seconds: 1));
      expect(cubit.state.status, LinkChildStatus.expired);
      expect(cubit.state.remaining, Duration.zero);
      cubit.close();
      async.flushMicrotasks();
    });
  });

  test(
    'on resume it falls back to GET current when the socket event was missed',
    () {
      fakeAsync((async) {
        when(() => repository.getCurrentLinkCode()).thenAnswer(
          (_) async => Right(
            code().copyWith(state: LinkCodeState.claimed, claimedBy: child),
          ),
        );
        final cubit = build(async);
        cubit.start();
        async.flushMicrotasks();
        cubit.onResumed();
        async.flushMicrotasks();
        expect(cubit.state.status, LinkChildStatus.claimed);
        expect(cubit.state.child, child);
        cubit.close();
        async.flushMicrotasks();
      });
    },
  );

  test('on resume an expired code shows the expired state', () {
    fakeAsync((async) {
      when(() => repository.getCurrentLinkCode()).thenAnswer(
        (_) async => const Left(
          ServerFailure('gone', code: 'LINK_CODE_INVALID_OR_EXPIRED'),
        ),
      );
      final cubit = build(async);
      cubit.start();
      async.flushMicrotasks();
      cubit.onResumed();
      async.flushMicrotasks();
      expect(cubit.state.status, LinkChildStatus.expired);
      cubit.close();
      async.flushMicrotasks();
    });
  });

  test('confirm links the child (the repository upserts the child row)', () {
    fakeAsync((async) {
      when(
        () => repository.confirmLink(),
      ).thenAnswer((_) async => const Right(linked));
      final cubit = build(async);
      cubit.start();
      async.flushMicrotasks();
      claims.add(const LinkClaim(child: child));
      async.flushMicrotasks();
      cubit.confirm();
      async.flushMicrotasks();
      expect(cubit.state.status, LinkChildStatus.linked);
      expect(cubit.state.linkedChild, linked);
      verify(() => repository.confirmLink()).called(1);

      cubit.close();
      async.flushMicrotasks();
      verifyNever(() => repository.cancelLinkCode());
    });
  });

  test('a failed confirm keeps the claimed child and shows the error code', () {
    fakeAsync((async) {
      when(() => repository.confirmLink()).thenAnswer(
        (_) async =>
            const Left(ServerFailure('x', code: 'MAX_CHILDREN_REACHED')),
      );
      final cubit = build(async);
      cubit.start();
      async.flushMicrotasks();
      claims.add(const LinkClaim(child: child));
      async.flushMicrotasks();
      cubit.confirm();
      async.flushMicrotasks();
      expect(cubit.state.status, LinkChildStatus.failure);
      expect(cubit.state.errorCode, 'MAX_CHILDREN_REACHED');
      cubit.close();
      async.flushMicrotasks();
    });
  });

  test('abandoning the flow cancels the unused code', () {
    fakeAsync((async) {
      final cubit = build(async);
      cubit.start();
      async.flushMicrotasks();
      cubit.close();
      async.flushMicrotasks();
      verify(() => repository.cancelLinkCode()).called(1);
    });
  });
}
