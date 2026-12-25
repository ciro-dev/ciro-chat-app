import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/routing/app_router.dart';
import 'package:ciro_chat_app/core/utils/phone_number.dart';
import 'package:ciro_chat_app/features/call_history/domain/entities/call_history_record.dart';
import 'package:ciro_chat_app/features/call_history/presentation/pages/call_information_screen.dart';
import 'package:ciro_chat_app/features/call_history/presentation/pages/dialpad_screen.dart';
import 'package:ciro_chat_app/features/call_history/presentation/pages/new_contact_screen.dart';
import 'package:ciro_chat_app/features/call_history/presentation/widgets/call_actions.dart';
import 'package:ciro_chat_app/features/chat/domain/entities/chat_session.dart';
import 'package:ciro_chat_app/features/chat/presentation/bloc/chat_cubit.dart';
import 'package:ciro_chat_app/features/contacts/data/contacts_service.dart';
import 'package:ciro_chat_app/features/profile/domain/entities/user_profile.dart';
import 'package:ciro_chat_app/features/profile/presentation/bloc/profile_cubit.dart';
import 'package:ciro_chat_app/features/video_call/presentation/bloc/call_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../family_allowance/presentation/ui_test_helpers.dart';

class _MockCallCubit extends MockCubit<CallState> implements CallCubit {}

class _MockChatCubit extends MockCubit<ChatState> implements ChatCubit {}

class _MockProfileCubit extends MockCubit<ProfileState>
    implements ProfileCubit {}

const _phone = '+966501234567';

ChatSession _chat({
  String id = 'room1',
  String phone = _phone,
  ChatRoomType type = ChatRoomType.PRIVATE,
}) => ChatSession(
  id: id,
  name: 'Sara Ali',
  lastMessage: '',
  timestamp: DateTime(2026),
  avatarUrl: '',
  phoneNumber: phone,
  type: type,
);

/// Every button on the call screens does what its label says.
void main() {
  late _MockCallCubit calls;
  late _MockChatCubit chats;
  ChatSession? opened;

  setUpAll(initUiTests);

  setUp(() {
    opened = null;
    calls = _MockCallCubit();
    stub<CallCubit, CallState>(calls, const CallIdle());
    chats = _MockChatCubit();
    when(() => chats.recentChatsStream).thenAnswer((_) => Stream.value([]));
    when(() => chats.watchLocalContacts).thenAnswer((_) => Stream.value([]));
    when(() => chats.getRoomById(any())).thenAnswer((_) async => null);
    when(() => chats.getLocalContactName(any())).thenAnswer((_) async => '');
    when(() => chats.silentSyncContacts()).thenAnswer((_) async => true);
  });

  Future<void> pump(
    WidgetTester tester,
    Widget screen, {
    Locale locale = const Locale('en'),
    String myPhone = '+966509999999',
  }) async {
    final router = <String, WidgetBuilder>{
      AppRouterName.chatRoom: (context) {
        opened = GoRouterState.of(context).extra as ChatSession?;
        return const Scaffold(body: Text('chat room'));
      },
      '/screen': (_) => MultiBlocProvider(
        providers: [
          BlocProvider<CallCubit>.value(value: calls),
          BlocProvider<ChatCubit>.value(value: chats),
          BlocProvider<ProfileCubit>.value(
            value: stub<ProfileCubit, ProfileState>(
              _MockProfileCubit(),
              ProfileState(
                profile: UserProfile(
                  id: 'me',
                  name: 'Me',
                  phoneNumber: myPhone,
                ),
              ),
            ),
          ),
        ],
        child: ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, __) => screen,
        ),
      ),
    };
    await pumpUi(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => context.push('/screen'),
            child: const Text('home'),
          ),
        ),
      ),
      locale: locale,
      width: 390,
      height: 844,
      extraRoutes: router,
    );
    await tester.tap(find.text('home'));
    await tester.pumpAndSettle();
  }

  // Not pumpAndSettle: that would wait until the message is gone.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  group('Call information', () {
    Future<void> open(
      WidgetTester tester, {
      bool isGroup = false,
      String userId = _phone,
      Locale locale = const Locale('en'),
    }) => pump(
      tester,
      CallInformationScreen(
        record: CallHistoryRecord(
          id: 'c1',
          contactUserId: userId,
          contactName: 'Sara Ali',
          avatarUrl: 'https://cdn/a.png',
          direction: CallDirection.incoming,
          outcome: CallOutcome.missed,
          callType: CallType.voice,
          startedAt: DateTime(2026).millisecondsSinceEpoch,
          isGroup: isGroup,
        ),
      ),
      locale: locale,
    );

    Future<void> tapButton(WidgetTester tester, IconData icon) async {
      await tester.tap(find.byIcon(icon));
      await settle(tester);
    }

    for (final (icon, isVideo) in [
      (Icons.videocam_outlined, true),
      (Icons.call_outlined, false),
    ]) {
      testWidgets('calls the person back (video: $isVideo)', (tester) async {
        await open(tester);
        await tapButton(tester, icon);
        verify(
          () => calls.initiateCall(
            targetUserId: _phone,
            targetName: 'Sara Ali',
            targetAvatarUrl: 'https://cdn/a.png',
            isVideo: isVideo,
          ),
        ).called(1);
      });

      testWidgets('calls the group back (video: $isVideo)', (tester) async {
        await open(tester, isGroup: true, userId: 'group1');
        await tapButton(tester, icon);
        verify(
          () => calls.startGroupCall(chatRoomId: 'group1', isVideo: isVideo),
        ).called(1);
      });
    }

    testWidgets('no second call during a call', (tester) async {
      stub<CallCubit, CallState>(
        calls,
        const CallActive(contactName: 'Omar', livekitUrl: '', livekitToken: ''),
      );
      await open(tester);
      await tapButton(tester, Icons.call_outlined);
      expect(find.text(tr(const Locale('en'), 'calls_busy')), findsOneWidget);
      verifyNever(
        () => calls.initiateCall(
          targetUserId: any(named: 'targetUserId'),
          targetName: any(named: 'targetName'),
          targetAvatarUrl: any(named: 'targetAvatarUrl'),
          isVideo: any(named: 'isVideo'),
        ),
      );
    });

    testWidgets('Message opens the chat with that person', (tester) async {
      when(() => chats.recentChatsStream).thenAnswer(
        (_) => Stream.value([
          _chat(id: 'group', type: ChatRoomType.GROUP),
          _chat(id: 'other', phone: '+966500000000'),
          _chat(id: 'right'),
        ]),
      );
      await open(tester);
      await tapButton(tester, Icons.chat_bubble_outline);
      expect(find.text('chat room'), findsOneWidget);
      expect(opened?.id, 'right');
    });

    testWidgets('Message starts a chat with a contact without one', (
      tester,
    ) async {
      when(
        () => chats.watchLocalContacts,
      ).thenAnswer((_) => Stream.value([_chat(id: 'user1')]));
      await open(tester);
      await tapButton(tester, Icons.chat_bubble_outline);
      expect(find.text('chat room'), findsOneWidget);
      expect(opened?.id, '');
      expect(opened?.contactUserId, 'user1');
    });

    testWidgets('Message opens the group chat', (tester) async {
      when(
        () => chats.getRoomById('group1'),
      ).thenAnswer((_) async => _chat(id: 'group1', type: ChatRoomType.GROUP));
      await open(tester, isGroup: true, userId: 'group1');
      await tapButton(tester, Icons.chat_bubble_outline);
      expect(opened?.id, 'group1');
    });

    for (final locale in kLocales) {
      for (final (isGroup, message) in [
        (false, 'calls_chat_unavailable'),
        (true, 'calls_group_unavailable'),
      ]) {
        testWidgets('Message explains when there is no chat '
            '(group: $isGroup, ${locale.languageCode})', (tester) async {
          await open(tester, isGroup: isGroup, locale: locale);
          await tapButton(tester, Icons.chat_bubble_outline);
          expect(find.text('chat room'), findsNothing);
          expect(find.text(tr(locale, message)), findsOneWidget);
          expectNoOverflow(tester);
        });
      }
    }
  });

  group('Dialpad', () {
    Future<void> dial(WidgetTester tester, String number) async {
      for (final key in number.split('')) {
        if (key == '+') {
          await tester.longPress(find.widgetWithText(GestureDetector, '0'));
        } else {
          await tester.tap(find.widgetWithText(GestureDetector, key));
        }
        await tester.pump();
      }
      await tester.tap(find.byIcon(Icons.call));
      await settle(tester);
    }

    void verifyCalled(String phone, String name) => verify(
      () => calls.initiateCall(
        targetUserId: phone,
        targetName: name,
        targetAvatarUrl: '',
        isVideo: false,
      ),
    ).called(1);

    testWidgets('calls a local number under its contact name', (tester) async {
      when(
        () => chats.getLocalContactName(_phone),
      ).thenAnswer((_) async => 'Sara Ali');
      await pump(tester, const DialpadScreen());
      await dial(tester, '0501234567');
      verifyCalled(_phone, 'Sara Ali');
    });

    testWidgets('holding 0 types the + of another country', (tester) async {
      await pump(tester, const DialpadScreen());
      await dial(tester, '+201012345678');
      expect(find.text('+201012345678'), findsOneWidget);
      verifyCalled('+201012345678', '+201012345678');
    });

    for (final locale in kLocales) {
      for (final (number, message) in [
        ('12', 'calls_invalid_number'),
        ('*0501234567', 'calls_invalid_number'),
        ('0509999999', 'calls_own_number'),
      ]) {
        testWidgets('refuses $number (${locale.languageCode})', (tester) async {
          await pump(tester, const DialpadScreen(), locale: locale);
          await dial(tester, number);
          expect(find.text(tr(locale, message)), findsOneWidget);
          verifyNever(
            () => calls.initiateCall(
              targetUserId: any(named: 'targetUserId'),
              targetName: any(named: 'targetName'),
              targetAvatarUrl: any(named: 'targetAvatarUrl'),
              isVideo: any(named: 'isVideo'),
            ),
          );
          expectNoOverflow(tester);
        });
      }
    }
  });

  group('New contact', () {
    late List<String> saved;

    Future<void> openForm(
      WidgetTester tester, {
      SaveContactResult result = SaveContactResult.saved,
      Locale locale = const Locale('en'),
    }) {
      saved = [];
      return pump(
        tester,
        NewContactScreen(
          save:
              ({required firstName, required lastName, required phone}) async {
                saved = [firstName, lastName, phone];
                return result;
              },
        ),
        locale: locale,
      );
    }

    Future<void> fillAndSave(
      WidgetTester tester, {
      required String first,
      required String phone,
    }) async {
      await tester.enterText(find.byType(TextField).at(0), first);
      await tester.enterText(find.byType(TextField).at(1), 'Ali');
      await tester.enterText(find.byType(TextField).at(2), phone);
      await tester.tap(find.byType(ElevatedButton));
      await settle(tester);
    }

    for (final locale in kLocales) {
      testWidgets('saves and closes (${locale.languageCode})', (tester) async {
        await openForm(tester, locale: locale);
        await fillAndSave(tester, first: ' Sara ', phone: '0501234567');
        expect(saved, ['Sara', 'Ali', _phone]);
        verify(() => chats.silentSyncContacts()).called(1);
        expect(find.byType(NewContactScreen), findsNothing);
        expect(
          find.text(tr(locale, 'calls_new_contact_saved')),
          findsOneWidget,
        );
      });

      for (final (result, message) in [
        (SaveContactResult.noAccess, 'calls_new_contact_no_access'),
        (SaveContactResult.failed, 'calls_new_contact_failed'),
      ]) {
        testWidgets('stays open on ${result.name} (${locale.languageCode})', (
          tester,
        ) async {
          await openForm(tester, result: result, locale: locale);
          await fillAndSave(tester, first: 'Sara', phone: '501234567');
          expect(find.text(tr(locale, message)), findsOneWidget);
          expect(find.text('Sara'), findsOneWidget);
          verifyNever(() => chats.silentSyncContacts());
          expectNoOverflow(tester);
        });
      }
    }

    testWidgets('needs a name and a full number', (tester) async {
      const en = Locale('en');
      await openForm(tester);
      await tester.tap(find.byType(ElevatedButton));
      await settle(tester);
      expect(
        find.text(tr(en, 'calls_new_contact_name_required')),
        findsOneWidget,
      );
      await fillAndSave(tester, first: 'Sara', phone: '');
      expect(find.text(tr(en, 'calls_invalid_number')), findsOneWidget);
      expect(saved, isEmpty);
    });
  });

  group('internationalNumber', () {
    for (final (typed, code, expected) in [
      ('0501234567', '966', _phone),
      ('501234567', '966', _phone),
      ('966501234567', '966', _phone),
      ('00966501234567', null, _phone),
      ('+966 50-123 4567', '20', _phone),
      ('٠٥٠١٢٣٤٥٦٧', '966', _phone),
      ('01012345678', '20', '+201012345678'),
      ('050.123/4567', '966', _phone),
      // Copied numbers can carry marks that nobody sees.
      ('\u202a+966501234567\u202c', '20', _phone),
      // An Indian mobile number can itself start with 91.
      ('9123456789', '91', '+919123456789'),
      ('0501234567', null, null),
      ('', '966', null),
      ('12', '966', null),
      ('050#234567', '966', null),
    ]) {
      test('"$typed" in $code', () {
        expect(internationalNumber(typed, countryCode: code), expected);
      });
    }

    test('countryCodeOf', () {
      expect(countryCodeOf(_phone), '966');
      expect(countryCodeOf('+201012345678'), '20');
      expect(countryCodeOf('+18765551234'), '1');
      expect(countryCodeOf(''), null);
    });
  });
}
