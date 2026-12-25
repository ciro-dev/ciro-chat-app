import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/core/network/dio_client.dart';
import 'package:ciro_chat_app/features/auth/presentation/widgets/code_field.dart';
import 'package:ciro_chat_app/features/profile/data/repositories/account_deletion_repository_impl.dart';
import 'package:ciro_chat_app/features/profile/domain/entities/account_deletion_info.dart';
import 'package:ciro_chat_app/features/profile/domain/entities/user_profile.dart';
import 'package:ciro_chat_app/features/profile/domain/repositories/account_deletion_repository.dart';
import 'package:ciro_chat_app/features/profile/presentation/bloc/delete_account_cubit.dart';
import 'package:ciro_chat_app/features/profile/presentation/bloc/profile_cubit.dart';
import 'package:ciro_chat_app/features/profile/presentation/pages/delete_account_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart' show Either, Left, Right;
import 'package:mocktail/mocktail.dart';

import '../family_allowance/presentation/ui_test_helpers.dart';

class _DioClient extends Mock implements DioClient {}

class _Repository extends Mock implements AccountDeletionRepository {}

class _ProfileCubit extends MockCubit<ProfileState> implements ProfileCubit {}

const _free = AccountDeletionInfo(translationMinutes: 12);
const _blocked = AccountDeletionInfo(blockers: [DeletionBlocker.paymentOpen]);
const _wrongCode = ServerFailure('Invalid or expired OTP', statusCode: 400);
const _refused = ServerFailure(
  'The account cannot be deleted yet',
  code: 'ACCOUNT_DELETION_BLOCKED',
  statusCode: 409,
);

void main() {
  /// Why the app signed the user out, once for each time.
  late List<String?> signedOut;

  setUp(() {
    signedOut = [];
    globalOnUnauthorizedRedirect = ({String? reason}) => signedOut.add(reason);
  });
  tearDown(() => globalOnUnauthorizedRedirect = null);

  group('repository', () {
    late RequestOptions sent;
    late Object? answer;
    late AccountDeletionRepositoryImpl repository;

    setUp(() {
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example'))
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              sent = options;
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: <String, dynamic>{'success': true, 'data': answer},
                ),
              );
            },
          ),
        );
      final client = _DioClient();
      when(() => client.dio).thenReturn(dio);
      repository = AccountDeletionRepositoryImpl(client);
    });

    test('reads what blocks the deletion and what is lost', () async {
      answer = {
        'canDelete': false,
        'blockers': ['WALLET_NOT_EMPTY', 'A_NEW_ONE'],
        'balanceHalalas': 500,
        'currency': 'SAR',
        'refund': null,
        'willLose': {'translationSeconds': 179},
      };

      expect(
        await repository.info(),
        const Right<Failure, AccountDeletionInfo>(
          AccountDeletionInfo(
            blockers: [DeletionBlocker.walletNotEmpty, DeletionBlocker.other],
            translationMinutes: 2,
          ),
        ),
      );
      expect(sent.path, '/users/me/deletion');
    });

    test('an answer without the list is an error, not "free"', () async {
      answer = <String, dynamic>{};
      expect((await repository.info()).isLeft(), isTrue);
    });

    test('asks for a code and deletes with it', () async {
      answer = null;
      expect((await repository.sendCode()).isRight(), isTrue);
      expect((sent.method, sent.path), ('POST', '/users/me/deletion/send-otp'));

      expect((await repository.confirm('123456')).isRight(), isTrue);
      expect((sent.method, sent.path), ('POST', '/users/me/deletion/confirm'));
      expect(sent.data, {'code': '123456'});
    });
  });

  group('cubit', () {
    late _Repository repository;

    setUp(() {
      repository = _Repository();
      when(repository.info).thenAnswer((_) async => const Right(_free));
      when(repository.sendCode).thenAnswer((_) async => const Right(null));
      when(
        () => repository.confirm(any()),
      ).thenAnswer((_) async => const Right(null));
    });

    blocTest<DeleteAccountCubit, DeleteAccountState>(
      'shows the page, sends a code, deletes, and signs out',
      build: () => DeleteAccountCubit(repository),
      act: (cubit) async {
        await cubit.load();
        await cubit.sendCode();
        await cubit.confirm('123456');
      },
      expect: () => const [
        DeleteAccountState(busy: true),
        DeleteAccountState(info: _free),
        DeleteAccountState(info: _free, busy: true),
        DeleteAccountState(info: _free, codeSent: true),
        DeleteAccountState(info: _free, codeSent: true, busy: true),
      ],
      verify: (_) {
        verify(() => repository.confirm('123456')).called(1);
        expect(signedOut, ['account_deleted']);
      },
    );

    blocTest<DeleteAccountCubit, DeleteAccountState>(
      'a wrong code can be typed again',
      setUp: () => when(
        () => repository.confirm(any()),
      ).thenAnswer((_) async => const Left(_wrongCode)),
      build: () => DeleteAccountCubit(repository),
      seed: () => const DeleteAccountState(info: _free, codeSent: true),
      act: (cubit) => cubit.confirm('000000'),
      expect: () => const [
        DeleteAccountState(info: _free, codeSent: true, busy: true),
        DeleteAccountState(info: _free, codeSent: true, failure: _wrongCode),
      ],
      verify: (_) => expect(signedOut, isEmpty),
    );

    blocTest<DeleteAccountCubit, DeleteAccountState>(
      'a new blocker is shown in place of the code',
      setUp: () {
        when(repository.info).thenAnswer((_) async => const Right(_blocked));
        when(
          () => repository.confirm(any()),
        ).thenAnswer((_) async => const Left(_refused));
      },
      build: () => DeleteAccountCubit(repository),
      seed: () => const DeleteAccountState(info: _free, codeSent: true),
      act: (cubit) => cubit.confirm('123456'),
      expect: () => const [
        DeleteAccountState(info: _free, codeSent: true, busy: true),
        DeleteAccountState(info: _blocked),
      ],
      verify: (_) => expect(signedOut, isEmpty),
    );

    test('signs out also when the page was closed meanwhile', () async {
      final cubit = DeleteAccountCubit(repository);
      final deleting = cubit.confirm('123456');
      await cubit.close();
      await deleting;
      expect(signedOut, ['account_deleted']);
    });

    test('a second tap does nothing while a request runs', () async {
      final cubit = DeleteAccountCubit(repository);
      await Future.wait([cubit.confirm('123456'), cubit.confirm('123456')]);
      verify(() => repository.confirm(any())).called(1);
      await cubit.close();
    });
  });

  group('page', () {
    setUpAll(initUiTests);

    late _Repository repository;

    Future<void> open(
      WidgetTester tester,
      Locale locale,
      Either<Failure, AccountDeletionInfo> info, {
      double textScale = 1,
    }) async {
      repository = _Repository();
      when(repository.info).thenAnswer((_) async => info);
      when(repository.sendCode).thenAnswer((_) async => const Right(null));
      when(
        () => repository.confirm(any()),
      ).thenAnswer((_) async => const Left(_wrongCode));
      await pumpUi(
        tester,
        ScreenUtilInit(
          designSize: const Size(375, 812),
          builder: (_, _) => const DeleteAccountPage(),
        ),
        providers: [
          BlocProvider<ProfileCubit>.value(
            value: stub<_ProfileCubit, ProfileState>(
              _ProfileCubit(),
              const ProfileState(
                profile: UserProfile(
                  id: 'u1',
                  name: 'Sara',
                  phoneNumber: '+966500000001',
                ),
              ),
            ),
          ),
          BlocProvider<DeleteAccountCubit>(
            create: (_) => DeleteAccountCubit(repository)..load(),
          ),
        ],
        locale: locale,
        textScale: textScale,
        height: 2400,
      );
    }

    for (final locale in kLocales) {
      testWidgets('says that sent messages stay ($locale)', (tester) async {
        await open(tester, locale, const Right(_free), textScale: 2);

        expect(
          find.text(tr(locale, 'delete_account.stays_messages')),
          findsOneWidget,
        );
        expect(
          find.text(
            tr(locale, 'delete_account.goes_minutes', args: {'minutes': '12'}),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('+966500000001'), findsOneWidget);
        expectHealthyScreen(tester, locale);
      });

      testWidgets('deletes only after the red button ($locale)', (
        tester,
      ) async {
        await open(tester, locale, const Right(_free));
        await tester.tap(find.text(tr(locale, 'profile_change_phone_btn')));
        await tester.pump();
        await tester.pump();

        await tester.enterText(find.byType(EditableText), '123456');
        await tester.pump();
        verifyNever(() => repository.confirm(any()));

        await tester.tap(find.text(tr(locale, 'delete_account.confirm')));
        await tester.pump();
        await tester.pump();
        verify(() => repository.confirm('123456')).called(1);
        expect(
          find.text(tr(locale, 'profile_verify_phone_invalid')),
          findsOneWidget,
        );
        expectNoRawMessage(tester, _wrongCode.message);
        expect(
          tester.widget<CodeField>(find.byType(CodeField)).controller.text,
          isEmpty,
        );
        expectHealthyScreen(tester, locale);
        await tester.pump(const Duration(seconds: 5));
        await tester.pump(const Duration(seconds: 1));
      });

      for (final blocker in DeletionBlocker.values) {
        testWidgets('explains ${blocker.name} ($locale)', (tester) async {
          await open(
            tester,
            locale,
            Right(AccountDeletionInfo(blockers: [blocker])),
          );
          expect(
            find.text(tr(locale, 'delete_account.blocked_${blocker.name}')),
            findsOneWidget,
          );
          expect(
            find.text(tr(locale, 'profile_change_phone_btn')),
            findsNothing,
          );
          expectHealthyScreen(tester, locale);
        });
      }
    }

    testWidgets('without internet it offers to try again', (tester) async {
      const en = Locale('en');
      await open(tester, en, const Left(ServerFailure('No Internet')));
      expect(find.text(tr(en, 'profile_error_offline')), findsOneWidget);

      when(repository.info).thenAnswer((_) async => const Right(_free));
      await tester.tap(find.text(tr(en, 'profile_retry')));
      await tester.pump();
      await tester.pump();
      expect(find.text(tr(en, 'delete_account.intro')), findsOneWidget);
    });
  });
}
