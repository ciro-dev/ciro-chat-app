import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/core/routing/app_router.dart';
import 'package:ciro_chat_app/features/chat/presentation/bloc/chat_cubit.dart';
import 'package:ciro_chat_app/features/contacts/data/contacts_service.dart';
import 'package:ciro_chat_app/features/contacts/presentation/pages/contacts_access_page.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../family_allowance/presentation/ui_test_helpers.dart';

class _Contacts extends Mock implements ContactsService {}

class _Chat extends MockCubit<ChatState> implements ChatCubit {}

void main() {
  setUpAll(initUiTests);

  late _Contacts contacts;
  late _Chat chat;

  setUp(() {
    contacts = _Contacts();
    getIt.registerSingleton<ContactsService>(contacts);
    addTearDown(() => getIt.unregister<ContactsService>());
    chat = stub<_Chat, ChatState>(_Chat(), ChatInitial());
    when(chat.silentSyncContacts).thenAnswer((_) async => true);
  });

  Future<void> open(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double textScale = 1,
  }) {
    return pumpUi(
      tester,
      const ContactsAccessPage(),
      locale: locale,
      textScale: textScale,
      providers: [BlocProvider<ChatCubit>.value(value: chat)],
      extraRoutes: {
        AppRouterName.home: (_) => const Scaffold(body: Text('home')),
      },
    );
  }

  for (final locale in kLocales) {
    testWidgets('says what is sent before the phone asks ($locale)', (
      tester,
    ) async {
      await open(tester, locale: locale, textScale: 2);
      expectHealthyScreen(tester, locale);
      expect(find.text(tr(locale, 'contacts.upload')), findsOneWidget);
      verifyNever(contacts.allow);
    });
  }

  testWidgets('continues to the question of the phone, then syncs', (
    tester,
  ) async {
    when(contacts.allow).thenAnswer((_) async => ContactsAnswer.allowed);
    await open(tester);
    await tester.tap(find.text(tr(const Locale('en'), 'contacts.continue')));
    await tester.pumpAndSettle();
    verify(chat.silentSyncContacts).called(1);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('goes on without contacts after a refusal', (tester) async {
    when(contacts.allow).thenAnswer((_) async => ContactsAnswer.refused);
    await open(tester);
    await tester.tap(find.text(tr(const Locale('en'), 'contacts.continue')));
    await tester.pumpAndSettle();
    verifyNever(chat.silentSyncContacts);
    expect(find.text('home'), findsOneWidget);
  });

  final skip = find.text(tr(const Locale('en'), 'contacts.not_now'));

  testWidgets(
    'can be skipped on Android',
    variant: TargetPlatformVariant.only(TargetPlatform.android),
    (tester) async {
      await open(tester);
      await tester.tap(skip);
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      verifyNever(contacts.allow);
    },
  );

  testWidgets(
    'has one way on for an iPhone',
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    (tester) async {
      await open(tester);
      expect(skip, findsNothing);
    },
  );
}
