import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/features/chat/presentation/bloc/chat_cubit.dart';
import 'package:ciro_chat_app/features/moderation/domain/entities/blocked_person.dart';
import 'package:ciro_chat_app/features/moderation/domain/entities/report_reason.dart';
import 'package:ciro_chat_app/features/moderation/domain/entities/report_target.dart';
import 'package:ciro_chat_app/features/moderation/domain/repositories/moderation_repository.dart';
import 'package:ciro_chat_app/features/moderation/presentation/pages/blocked_people_page.dart';
import 'package:ciro_chat_app/features/moderation/presentation/widgets/block_person.dart';
import 'package:ciro_chat_app/features/reels/presentation/bloc/reels_feed_bloc.dart';
import 'package:ciro_chat_app/features/status/presentation/bloc/status_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

import '../family_allowance/presentation/ui_test_helpers.dart';

class _Chat extends MockCubit<ChatState> implements ChatCubit {}

class _Statuses extends MockCubit<StatusState> implements StatusCubit {}

class _Reels extends MockBloc<ReelsFeedEvent, ReelsFeedState>
    implements ReelsFeedBloc {}

class _Moderation extends Mock implements ModerationRepository {}

void main() {
  late _Chat chat;
  late _Statuses statuses;
  late _Reels reels;
  late _Moderation moderation;

  setUpAll(() async {
    await initUiTests();
    registerFallbackValue(const ReportTarget.user(''));
    registerFallbackValue(ReportReason.spam);
    registerFallbackValue(const ReelsCreatorBlocked(''));
  });

  setUp(() {
    chat = stub<_Chat, ChatState>(_Chat(), ChatInitial());
    statuses = stub<_Statuses, StatusState>(_Statuses(), StatusInitial());
    reels = _Reels();
    moderation = _Moderation();
    getIt
      ..registerSingleton<ReelsFeedBloc>(reels)
      ..registerSingleton<ModerationRepository>(moderation);
    when(() => statuses.loadRecentStatuses()).thenAnswer((_) async {});
    when(
      () => moderation.report(
        any(),
        any(),
        customReason: any(named: 'customReason'),
      ),
    ).thenAnswer((_) async => const Right(false));
  });

  tearDown(getIt.reset);

  List<BlocProvider> providers() => [
    BlocProvider<ChatCubit>.value(value: chat),
    BlocProvider<StatusCubit>.value(value: statuses),
  ];

  /// Shows a button that runs [open], taps it and returns what it answers.
  Future<List<bool>> open(
    WidgetTester tester,
    Future<bool> Function(BuildContext context) open, {
    Locale locale = const Locale('en'),
  }) async {
    final answers = <bool>[];
    await pumpUi(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => answers.add(await open(context)),
          child: const Text('open'),
        ),
      ),
      providers: providers(),
      locale: locale,
      scaffold: true,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return answers;
  }

  Future<bool> blockSara(BuildContext context) =>
      blockPerson(context, userId: 'u1', name: 'Sara');

  Future<void> choose(WidgetTester tester, String key) async {
    await tester.tap(find.text(tr(const Locale('en'), key)));
    await tester.pumpAndSettle();
  }

  group('blocking a person', () {
    testWidgets('asks first, and Cancel changes nothing', (tester) async {
      final answers = await open(tester, blockSara);
      expect(find.text('Block Sara?'), findsOneWidget);

      await choose(tester, 'moderation.cancel');

      expect(answers, [false]);
      verifyNever(() => chat.blockUser(any()));
    });

    testWidgets('takes their statuses and reels off the phone', (tester) async {
      when(() => chat.blockUser('u1')).thenAnswer((_) async => true);
      final answers = await open(tester, blockSara);

      await choose(tester, 'moderation.block');

      expect(answers, [true]);
      verify(() => reels.add(const ReelsCreatorBlocked('u1'))).called(1);
      verify(() => statuses.loadRecentStatuses()).called(1);
      expect(find.text('Sara is blocked'), findsOneWidget);
    });

    testWidgets('can report them at the same time', (tester) async {
      when(() => chat.blockUser('u1')).thenAnswer((_) async => true);
      await open(tester, blockSara);

      await choose(tester, 'moderation.block_and_report');
      await choose(tester, 'reels.report_reason_harassment');
      await choose(tester, 'reels.report_submit');

      final sent = verify(
        () => moderation.report(captureAny(), ReportReason.harassment),
      ).captured.single;
      expect(sent, const ReportTarget.user('u1'));
    });

    testWidgets('says so when it did not work', (tester) async {
      when(() => chat.blockUser('u1')).thenAnswer((_) async => false);
      final answers = await open(tester, blockSara);

      await choose(tester, 'moderation.block_and_report');

      expect(answers, [false]);
      expect(
        find.text(tr(const Locale('en'), 'moderation.failed')),
        findsOneWidget,
      );
      verifyNever(() => reels.add(any()));
    });
  });

  testWidgets('the sheet of a status reports the status, not the person', (
    tester,
  ) async {
    final answers = await open(
      tester,
      (context) => showModerationSheet(
        context,
        target: const ReportTarget.status('s1'),
        userId: 'u1',
        name: 'Sara',
      ),
    );

    await choose(tester, 'moderation.report_status');
    await choose(tester, 'reels.report_reason_nudity');
    await choose(tester, 'reels.report_submit');

    final sent = verify(
      () => moderation.report(captureAny(), ReportReason.nudity),
    ).captured.single;
    expect(sent, const ReportTarget.status('s1'));
    expect(answers, [false]);
  });

  group('the page of blocked people', () {
    const sara = BlockedPerson(id: 'u1', name: 'Sara', ciroId: 'sara_1');
    const noName = BlockedPerson(id: 'u2', name: '', ciroId: 'ali_2');

    testWidgets('unblocks a person and takes them off the list', (
      tester,
    ) async {
      when(
        () => moderation.blockedPeople(),
      ).thenAnswer((_) async => const Right([sara, noName]));
      when(() => chat.unblockUser('u1')).thenAnswer((_) async => true);
      await pumpUi(tester, const BlockedPeoplePage(), providers: providers());
      expect(find.text('Sara'), findsOneWidget);
      expect(find.text('ali_2'), findsNWidgets(2));

      await tester.tap(
        find.text(tr(const Locale('en'), 'moderation.unblock')).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Sara'), findsNothing);
      expect(find.text('ali_2'), findsNWidgets(2));
    });

    testWidgets('offers another try without a connection', (tester) async {
      when(
        () => moderation.blockedPeople(),
      ).thenAnswer((_) async => Left(ServerFailure('offline')));
      await pumpUi(tester, const BlockedPeoplePage(), providers: providers());

      when(
        () => moderation.blockedPeople(),
      ).thenAnswer((_) async => const Right([]));
      await choose(tester, 'reels.retry');

      expect(
        find.text(tr(const Locale('en'), 'moderation.blocked_people_empty')),
        findsOneWidget,
      );
    });
  });

  for (final locale in kLocales) {
    testWidgets(
      'dialog and sheets fit a small phone (${locale.languageCode})',
      (tester) async {
        when(() => chat.blockUser('u1')).thenAnswer((_) async => true);
        await open(tester, blockSara, locale: locale);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text(tr(locale, 'moderation.block_and_report')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text(tr(locale, 'moderation.report_user')), findsOneWidget);
      },
    );
  }
}
