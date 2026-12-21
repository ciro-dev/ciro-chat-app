import 'dart:async';

import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/link_code.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/repositories/family_repository.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/link_to_parent_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class MockFamilyRepository extends Mock implements FamilyRepository {}

void main() {
  late MockFamilyRepository repository;
  late StreamController<FamilyState> family;
  late LinkToParentCubit cubit;

  final preview = LinkPreview(
    parentName: 'Mona',
    expiresAt: DateTime.utc(2026, 11, 18, 10, 10),
  );

  setUp(() {
    repository = MockFamilyRepository();
    family = StreamController<FamilyState>.broadcast();
    when(() => repository.watchFamilyState()).thenAnswer((_) => family.stream);
    when(
      () => repository.previewLinkCode(any()),
    ).thenAnswer((_) async => Right(preview));
    cubit = LinkToParentCubit(repository);
  });

  tearDown(() async {
    await cubit.close();
    await family.close();
  });

  test('rejects payloads that are not a Ciro family link', () async {
    await cubit.onScanned('https://example.com/?c=abc');
    expect(cubit.state.status, LinkToParentStatus.invalidQr);
    verifyNever(() => repository.previewLinkCode(any()));
  });

  test('a valid scan previews the parent without claiming', () async {
    await cubit.onScanned('cirochat://family/link?c=abc_123');
    expect(cubit.state.status, LinkToParentStatus.preview);
    expect(cubit.state.preview?.parentName, 'Mona');
    expect(cubit.state.code, 'abc_123');
    verify(() => repository.previewLinkCode('abc_123')).called(1);
    verifyNever(() => repository.claimLinkCode(any()));
  });

  test('ignores further scans while a preview is on screen', () async {
    await cubit.onScanned('cirochat://family/link?c=abc');
    await cubit.onScanned('cirochat://family/link?c=other');
    verify(() => repository.previewLinkCode(any())).called(1);
  });

  for (final code in const [
    'LINK_CODE_INVALID_OR_EXPIRED',
    'LINK_CODE_ALREADY_USED',
    'CANNOT_LINK_SELF',
    'CHILD_ALREADY_LINKED',
    'ACCOUNT_IS_PARENT',
    'OFFLINE',
  ]) {
    test(
      'preview error $code maps to a failure state with that code',
      () async {
        when(() => repository.previewLinkCode(any())).thenAnswer(
          (_) async => Left(ServerFailure('raw backend text', code: code)),
        );
        await cubit.onScanned('cirochat://family/link?c=abc');
        expect(cubit.state.status, LinkToParentStatus.failure);
        expect(cubit.state.errorCode, code);
      },
    );
  }

  test(
    'claim moves to waiting, then linked when the role becomes child',
    () async {
      when(
        () => repository.claimLinkCode('abc'),
      ).thenAnswer((_) async => const Right(unit));
      await cubit.onScanned('cirochat://family/link?c=abc');
      await cubit.confirm();
      expect(cubit.state.status, LinkToParentStatus.waiting);

      family.add(
        const FamilyState(
          role: FamilyRole.child,
          parent: FamilyMember(id: 'p', name: 'Mona'),
        ),
      );
      await pumpEventQueue();
      expect(cubit.state.status, LinkToParentStatus.linked);
    },
  );

  test('a claim error maps to its code', () async {
    when(() => repository.claimLinkCode('abc')).thenAnswer(
      (_) async =>
          const Left(ServerFailure('x', code: 'LINK_CODE_ALREADY_USED')),
    );
    await cubit.onScanned('cirochat://family/link?c=abc');
    await cubit.confirm();
    expect(cubit.state.status, LinkToParentStatus.failure);
    expect(cubit.state.errorCode, 'LINK_CODE_ALREADY_USED');
  });

  test('scanAgain resets to scanning', () async {
    await cubit.onScanned('nope');
    cubit.scanAgain();
    expect(cubit.state.status, LinkToParentStatus.scanning);
    expect(cubit.state.errorCode, isNull);
  });
}
