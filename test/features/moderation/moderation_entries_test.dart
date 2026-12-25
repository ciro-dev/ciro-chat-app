import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/features/chat/domain/entities/chat_session.dart';
import 'package:ciro_chat_app/features/chat/domain/entities/message.dart';
import 'package:ciro_chat_app/features/chat/presentation/bloc/chat_cubit.dart';
import 'package:ciro_chat_app/features/chat/presentation/pages/chat_info_screen.dart';
import 'package:ciro_chat_app/features/chat/presentation/pages/chat_room_screen.dart';
import 'package:ciro_chat_app/features/chat/presentation/pages/group_info_page.dart';
import 'package:ciro_chat_app/features/chat/presentation/widgets/chat_input_bar.dart';
import 'package:ciro_chat_app/features/chat/presentation/widgets/message_bubble_widget.dart';
import 'package:ciro_chat_app/features/map/domain/entities/map_user.dart';
import 'package:ciro_chat_app/features/map/presentation/bloc/map_cubit.dart';
import 'package:ciro_chat_app/features/map/presentation/bloc/map_state.dart';
import 'package:ciro_chat_app/features/map/presentation/widgets/user_details_sheet.dart';
import 'package:ciro_chat_app/features/moderation/domain/entities/report_reason.dart';
import 'package:ciro_chat_app/features/moderation/domain/entities/report_target.dart';
import 'package:ciro_chat_app/features/moderation/domain/repositories/moderation_repository.dart';
import 'package:ciro_chat_app/features/reels/domain/entities/reel_comment.dart';
import 'package:ciro_chat_app/features/reels/presentation/bloc/comments_cubit.dart';
import 'package:ciro_chat_app/features/reels/presentation/bloc/reels_feed_bloc.dart';
import 'package:ciro_chat_app/features/reels/presentation/widgets/comments_sheet.dart';
import 'package:ciro_chat_app/features/status/domain/entities/status_entity.dart';
import 'package:ciro_chat_app/features/status/presentation/bloc/status_cubit.dart';
import 'package:ciro_chat_app/features/status/presentation/pages/story_viewer_screen.dart';
import 'package:ciro_chat_app/features/video_call/presentation/bloc/call_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

import '../family_allowance/presentation/ui_test_helpers.dart';

class _Chat extends MockCubit<ChatState> implements ChatCubit {}

class _Statuses extends MockCubit<StatusState> implements StatusCubit {}

class _Calls extends MockCubit<CallState> implements CallCubit {}

class _Comments extends MockCubit<CommentsState> implements CommentsCubit {}

class _Map extends MockCubit<MapState> implements MapCubit {}

class _Reels extends MockBloc<ReelsFeedEvent, ReelsFeedState>
    implements ReelsFeedBloc {}

class _Moderation extends Mock implements ModerationRepository {}

const _en = Locale('en');

/// Every place that shows something of another person must let the user
/// report it and block that person, with the ids the server expects.
void main() {
  late _Chat chat;
  late _Statuses statuses;
  late _Calls calls;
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
    calls = stub<_Calls, CallState>(_Calls(), const CallIdle());
    moderation = _Moderation();
    getIt
      ..registerSingleton<ReelsFeedBloc>(_Reels())
      ..registerSingleton<ModerationRepository>(moderation);

    when(() => chat.currentUserId).thenReturn('me');
    when(() => chat.currentUserPhone).thenReturn('+966500000001');
    when(() => chat.isUserBlocked(any())).thenReturn(false);
    when(() => chat.blockUser(any())).thenAnswer((_) async => true);
    when(() => chat.unblockUser(any())).thenAnswer((_) async => true);
    when(() => chat.getSharedMedia(any())).thenAnswer((_) async => []);
    when(() => chat.getLocalContactName(any())).thenAnswer((_) async => '');
    when(
      () => chat.recentChatsStream,
    ).thenAnswer((_) => const Stream<List<ChatSession>>.empty());
    when(
      () => chat.messageDeleteFailures,
    ).thenAnswer((_) => const Stream<String>.empty());
    when(() => chat.markRoomMessagesRead(any())).thenAnswer((_) async {});
    when(() => chat.typingUsersForRoom(any())).thenReturn({});
    when(() => chat.activeCallRoomIds).thenReturn(ValueNotifier({}));
    when(() => statuses.loadRecentStatuses()).thenAnswer((_) async {});
    when(() => statuses.markStatusAsViewed(any())).thenAnswer((_) async {});
    when(
      () => moderation.report(
        any(),
        any(),
        customReason: any(named: 'customReason'),
      ),
    ).thenAnswer((_) async => const Right(false));
  });

  tearDown(getIt.reset);

  Future<void> show(
    WidgetTester tester,
    Widget page, {
    List<BlocProvider> more = const [],
    bool scaffold = false,
    Locale locale = _en,
  }) => pumpUi(
    tester,
    ScreenUtilInit(designSize: const Size(375, 812), builder: (_, _) => page),
    providers: [
      BlocProvider<ChatCubit>.value(value: chat),
      BlocProvider<StatusCubit>.value(value: statuses),
      BlocProvider<CallCubit>.value(value: calls),
      ...more,
    ],
    scaffold: scaffold,
    locale: locale,
  );

  /// Not `pumpAndSettle`: the progress bar of a story never settles.
  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Finder text(String key) => find.text(tr(_en, key));

  Future<void> block(WidgetTester tester) async {
    await tap(
      tester,
      find.descendant(
        of: find.byType(AlertDialog),
        matching: text('moderation.block'),
      ),
    );
  }

  Future<ReportTarget> reportSpam(WidgetTester tester) async {
    await tap(tester, text('reels.report_reason_spam'));
    await tap(tester, text('reels.report_submit'));
    return verify(
          () => moderation.report(captureAny(), ReportReason.spam),
        ).captured.single
        as ReportTarget;
  }

  ChatSession session({ChatRoomType type = ChatRoomType.PRIVATE}) {
    final isGroup = type == ChatRoomType.GROUP;
    return ChatSession(
      id: 'room',
      name: isGroup ? 'Family' : 'Sara',
      lastMessage: '',
      timestamp: DateTime(2026),
      avatarUrl: '',
      phoneNumber: isGroup ? '' : '+966500000002',
      contactUserId: isGroup ? '' : 'sara-id',
      type: type,
      participants: const ['+966500000001', '+966500000002'],
    );
  }

  group('info of a private chat', () {
    testWidgets('blocks by user id, not by phone number', (tester) async {
      await show(tester, ChatInfoScreen(chatData: session()));
      await tap(tester, text('moderation.block'));
      await block(tester);
      verify(() => chat.blockUser('sara-id')).called(1);
    });

    testWidgets('reports the person', (tester) async {
      await show(tester, ChatInfoScreen(chatData: session()));
      await tap(tester, text('moderation.report'));
      expect(await reportSpam(tester), const ReportTarget.user('sara-id'));
    });

    testWidgets('offers no call to a blocked person, but Unblock', (
      tester,
    ) async {
      when(() => chat.isUserBlocked('sara-id')).thenReturn(true);
      await show(tester, ChatInfoScreen(chatData: session()));
      expect(text('chat.voice_call'), findsNothing);
      expect(text('chat.video_call'), findsNothing);
      await tap(tester, text('moderation.unblock'));
      verify(() => chat.unblockUser('sara-id')).called(1);
    });
  });

  group('info of a group', () {
    testWidgets('reports the group', (tester) async {
      await show(
        tester,
        GroupInfoPage(chatData: session(type: ChatRoomType.GROUP)),
      );
      await tap(tester, text('moderation.report_group'));
      expect(await reportSpam(tester), const ReportTarget.group('room'));
    });

    testWidgets('its call buttons call the group', (tester) async {
      await show(
        tester,
        GroupInfoPage(chatData: session(type: ChatRoomType.GROUP)),
      );
      await tap(tester, text('chat.voice_call'));
      verify(
        () => calls.startGroupCall(chatRoomId: 'room', isVideo: false),
      ).called(1);
    });
  });

  group('chat', () {
    setUp(() {
      chat = stub<_Chat, ChatState>(chat, const ChatRoomActive('room', []));
    });

    testWidgets('the menu blocks and reports the person', (tester) async {
      await show(tester, ChatRoomScreen(chatData: session()));
      expect(find.byType(ChatInputBar), findsOneWidget);

      await tap(tester, find.byIcon(Icons.more_vert));
      await tap(tester, text('moderation.report'));
      expect(await reportSpam(tester), const ReportTarget.user('sara-id'));

      await tap(tester, find.byIcon(Icons.more_vert));
      await tap(tester, text('moderation.block'));
      await block(tester);
      verify(() => chat.blockUser('sara-id')).called(1);
    });

    testWidgets('with a blocked person has no input bar and no call buttons', (
      tester,
    ) async {
      when(() => chat.isUserBlocked('sara-id')).thenReturn(true);
      await show(tester, ChatRoomScreen(chatData: session()));

      expect(find.byType(ChatInputBar), findsNothing);
      expect(find.byIcon(Icons.phone_outlined), findsNothing);
      expect(find.text('You blocked Sara'), findsOneWidget);

      await tap(tester, text('moderation.unblock'));
      verify(() => chat.unblockUser('sara-id')).called(1);
    });

    testWidgets('of a group can be reported, not blocked', (tester) async {
      await show(
        tester,
        ChatRoomScreen(chatData: session(type: ChatRoomType.GROUP)),
      );
      await tap(tester, find.byIcon(Icons.more_vert));
      expect(text('moderation.block'), findsNothing);
      await tap(tester, text('moderation.report'));
      expect(await reportSpam(tester), const ReportTarget.group('room'));
    });
  });

  group('message', () {
    Message message({required String from}) => Message(
      id: 'server-id',
      clientMessageId: 'client-id',
      roomId: 'room',
      senderId: from,
      senderName: 'Sara',
      text: 'hello',
      timestamp: DateTime.now(),
      status: MessageStatus.read,
    );

    Future<void> longPress(
      WidgetTester tester, {
      required String from,
      bool isGroup = false,
    }) async {
      await show(
        tester,
        MessageBubbleWidget(
          message: message(from: from),
          currentUserId: 'me',
          isGroup: isGroup,
        ),
        scaffold: true,
      );
      await tester.longPress(find.text('hello'));
      await tester.pumpAndSettle();
    }

    testWidgets('of another person is reported by its client id', (
      tester,
    ) async {
      await longPress(tester, from: 'sara-id');
      expect(text('moderation.block_person'), findsNothing);
      await tap(tester, text('moderation.report_message'));
      expect(await reportSpam(tester), const ReportTarget.message('client-id'));
    });

    testWidgets('in a group also lets the user block the sender', (
      tester,
    ) async {
      await longPress(tester, from: 'sara-id', isGroup: true);
      await tap(tester, text('moderation.block_person'));
      await block(tester);
      verify(() => chat.blockUser('sara-id')).called(1);
    });

    testWidgets('of the user can only be deleted', (tester) async {
      await longPress(tester, from: 'me', isGroup: true);
      expect(text('chat.delete_for_everyone'), findsOneWidget);
      expect(text('moderation.report_message'), findsNothing);
      expect(text('moderation.block_person'), findsNothing);
    });
  });

  group('status', () {
    StatusEntity status({required bool isMine}) => StatusEntity(
      id: 'status-id',
      authorId: 'sara-id',
      authorName: 'Sara',
      authorAvatar: '',
      timestamp: DateTime.now(),
      expiresAt: DateTime.now().add(const Duration(hours: 1)),
      textContent: 'hello',
      isMine: isMine,
    );

    testWidgets('of another person can be reported', (tester) async {
      await show(tester, StoryViewerScreen(statuses: [status(isMine: false)]));
      await tap(tester, find.byIcon(Icons.more_vert));
      await tap(tester, text('moderation.report_status'));
      expect(await reportSpam(tester), const ReportTarget.status('status-id'));
    });

    testWidgets('of the user has no such button', (tester) async {
      await show(tester, StoryViewerScreen(statuses: [status(isMine: true)]));
      expect(find.byIcon(Icons.more_vert), findsNothing);
    });
  });

  group('comments', () {
    late _Comments comments;

    ReelComment comment(String id, String authorId) => ReelComment(
      id: id,
      authorId: authorId,
      authorName: authorId,
      authorAvatarUrl: '',
      text: 'text of $id',
      createdAt: DateTime(2026),
    );

    setUp(() {
      comments = stub<_Comments, CommentsState>(
        _Comments(),
        CommentsState(
          status: CommentsStatus.ready,
          comments: [comment('c1', 'me'), comment('c2', 'sara-id')],
        ),
      );
      when(() => comments.isClosed).thenReturn(false);
      when(() => comments.reload()).thenAnswer((_) async {});
    });

    Future<void> showComments(WidgetTester tester) => show(
      tester,
      const CommentsSheet(),
      more: [BlocProvider<CommentsCubit>.value(value: comments)],
      scaffold: true,
    );

    testWidgets('only those of others have the menu', (tester) async {
      await showComments(tester);
      expect(find.byIcon(Icons.more_vert), findsOneWidget);
      await tap(tester, find.byIcon(Icons.more_vert));
      await tap(tester, text('moderation.report_comment'));
      expect(await reportSpam(tester), const ReportTarget.comment('c2'));
    });

    testWidgets('keep the text that could not be sent', (tester) async {
      final field = find.byType(TextField);
      String typed() => tester.widget<TextField>(field).controller!.text;
      await showComments(tester);
      await tester.enterText(field, 'Nice');

      when(() => comments.post('Nice')).thenAnswer((_) async => false);
      await tap(tester, find.byIcon(Icons.send));
      expect(typed(), 'Nice');

      when(() => comments.post('Nice')).thenAnswer((_) async => true);
      await tap(tester, find.byIcon(Icons.send));
      expect(typed(), isEmpty);
    });

    testWidgets('load again after a block', (tester) async {
      await showComments(tester);
      await tap(tester, find.byIcon(Icons.more_vert));
      await tap(tester, text('moderation.block_person'));
      await block(tester);
      verify(() => chat.blockUser('sara-id')).called(1);
      verify(() => comments.reload()).called(1);
    });
  });

  group('person on the map', () {
    late _Map map;

    MapUser person({String? phone}) => MapUser(
      id: 'sara-id',
      name: 'Sara',
      phoneNumber: phone,
      isOnline: false,
      latitude: 0,
      longitude: 0,
      lastUpdatedAt: DateTime.now(),
    );

    setUp(() {
      map = stub<_Map, MapState>(_Map(), const MapState());
      when(() => map.retry()).thenAnswer((_) async {});
    });

    /// In a sheet, as on the map page.
    Future<void> showPerson(WidgetTester tester, MapUser user) async {
      await show(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              builder: (_) => MultiBlocProvider(
                providers: [
                  BlocProvider<ChatCubit>.value(value: chat),
                  BlocProvider<StatusCubit>.value(value: statuses),
                  BlocProvider<CallCubit>.value(value: calls),
                  BlocProvider<MapCubit>.value(value: map),
                ],
                child: UserDetailsSheet(user: user),
              ),
            ),
            child: const Text('open'),
          ),
        ),
        scaffold: true,
      );
      await tap(tester, find.text('open'));
    }

    testWidgets('a block closes the sheet and loads the map again', (
      tester,
    ) async {
      await showPerson(tester, person());
      await tap(tester, find.byIcon(Icons.more_vert));
      await tap(tester, text('moderation.block_person'));
      await block(tester);
      await tester.pumpAndSettle();
      verify(() => chat.blockUser('sara-id')).called(1);
      verify(() => map.retry()).called(1);
      expect(find.byType(UserDetailsSheet), findsNothing);
    });

    testWidgets('says so when the chat does not open', (tester) async {
      when(
        () => chat.resolvePrivateRoom('sara-id'),
      ).thenAnswer((_) async => null);
      await showPerson(tester, person());
      await tap(tester, text('map_messaging'));
      expect(text('profile_user_chat_failed'), findsOneWidget);
    });

    testWidgets('has a call button only when the number is known', (
      tester,
    ) async {
      await showPerson(tester, person());
      expect(text('map_call'), findsNothing);
    });

    testWidgets('calls a contact by phone number', (tester) async {
      await showPerson(tester, person(phone: '+966500000002'));
      await tap(tester, text('map_call'));
      verify(
        () => calls.initiateCall(
          targetUserId: '+966500000002',
          targetName: 'Sara',
          targetAvatarUrl: '',
          isVideo: false,
        ),
      ).called(1);
    });
  });
}
