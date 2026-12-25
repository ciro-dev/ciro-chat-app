import 'dart:convert';
import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/core/routing/app_router.dart';
import 'package:ciro_chat_app/core/theme/app_constants.dart';
import 'package:ciro_chat_app/features/chat/domain/entities/chat_session.dart';
import 'package:ciro_chat_app/features/chat/presentation/bloc/chat_cubit.dart';
import 'package:ciro_chat_app/features/contacts/data/contacts_service.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/parent_wallet_cubit.dart';
import 'package:ciro_chat_app/features/profile/domain/entities/privacy_settings.dart';
import 'package:ciro_chat_app/features/profile/domain/entities/public_profile.dart';
import 'package:ciro_chat_app/features/profile/domain/entities/user_profile.dart';
import 'package:ciro_chat_app/features/profile/domain/repositories/profile_repository.dart';
import 'package:ciro_chat_app/features/profile/presentation/bloc/change_phone_cubit.dart';
import 'package:ciro_chat_app/features/profile/presentation/bloc/ciro_id_lookup_cubit.dart';
import 'package:ciro_chat_app/features/profile/presentation/bloc/privacy_cubit.dart';
import 'package:ciro_chat_app/features/profile/presentation/bloc/profile_cubit.dart';
import 'package:ciro_chat_app/features/profile/presentation/bloc/profile_form_cubit.dart';
import 'package:ciro_chat_app/features/profile/presentation/pages/ciro_id_scan_page.dart';
import 'package:ciro_chat_app/features/profile/presentation/pages/privacy_screen.dart';
import 'package:ciro_chat_app/features/profile/presentation/pages/profile_info_screen.dart';
import 'package:ciro_chat_app/features/profile/presentation/pages/profile_link_page.dart';
import 'package:ciro_chat_app/features/profile/presentation/pages/profile_main_screen.dart';
import 'package:ciro_chat_app/features/profile/presentation/pages/qr_code_screen.dart';
import 'package:ciro_chat_app/features/profile/presentation/pages/verify_new_phone_number_screen.dart';
import 'package:ciro_chat_app/features/profile/presentation/widgets/profile_avatar.dart';
import 'package:ciro_chat_app/features/profile/presentation/widgets/wallet_card.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pinput/pinput.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../family_allowance/presentation/ui_test_helpers.dart';
import '../translation/consent_stub.dart';
import '../payment/minutes_shop_stub.dart';

class _Repository extends Mock implements ProfileRepository {}

class _Wallet extends MockCubit<ParentWalletState>
    implements ParentWalletCubit {}

class _Contacts extends Mock implements ContactsService {}

class _Chat extends MockCubit<ChatState> implements ChatCubit {}

class _ChangePhone extends MockCubit<ChangePhoneState>
    implements ChangePhoneCubit {}

const _offline = ServerFailure('No Internet Connection');
const _sara = UserProfile(
  id: 'u1',
  name: 'Sara Ali',
  bio: 'Living the moment',
  ciroId: 'sara_1',
  email: 's@x.com',
  completionPercentage: 80,
  profileLink: 'https://ciro.app/u/sara_1/3f9a2b7c1d',
);

final _room = ChatSession(
  id: 'r1',
  name: 'Ali',
  lastMessage: '',
  timestamp: DateTime(2026),
  avatarUrl: '',
  phoneNumber: '',
);

/// [_sara] as it is read back from the device.
const _saraStored = UserProfile(id: 'u1', name: 'Sara Ali', ciroId: 'sara_1');
const _newUser = UserProfile(id: 'u1', name: 'New User');

void main() {
  setUpAll(initUiTests);

  late _Repository repository;
  late ProfileCubit profile;

  setUp(() {
    repository = _Repository();
    profile = ProfileCubit(repository);
    addTearDown(profile.close);
    when(repository.cachedProfile).thenAnswer((_) async => null);
  });

  void serverHas(Either<Failure, UserProfile> answer) =>
      when(repository.fetchProfile).thenAnswer((_) async => answer);

  Finder field(Locale locale, String labelKey) =>
      find.widgetWithText(TextField, tr(locale, labelKey));

  Future<void> tapSave(WidgetTester tester, Locale locale) async {
    await tester.tap(find.text(tr(locale, 'profile_save_info_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> pumpInfo(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double textScale = 1,
  }) async {
    final form = ProfileFormCubit(profile);
    addTearDown(form.close);
    await pumpUi(
      tester,
      const ProfileInfoScreen(),
      locale: locale,
      textScale: textScale,
      providers: [
        BlocProvider<ProfileCubit>.value(value: profile),
        BlocProvider<ProfileFormCubit>.value(value: form),
      ],
      extraRoutes: {
        AppRouterName.contactsAccess: (_) =>
            const Scaffold(body: Text('contacts question')),
      },
    );
  }

  group('ProfileInfoScreen', () {
    testWidgets('the bio can be cleared and only it is sent', (tester) async {
      const locale = Locale('en');
      serverHas(const Right(_sara));
      when(
        () => repository.updateProfile(bio: ''),
      ).thenAnswer((_) async => const Right(_sara));
      await pumpInfo(tester);

      expect(find.text('Sara Ali'), findsOneWidget);
      await tester.enterText(field(locale, 'profile_about_hint'), '');
      await tester.tap(field(locale, 'profile_name_hint'));
      await tester.pump();
      expect(find.text('Living the moment'), findsNothing);
      await tapSave(tester, locale);

      verify(() => repository.updateProfile(bio: '')).called(1);
      verifyNever(() => repository.changeCiroId(any()));
      expect(find.text('contacts question'), findsOneWidget);
    });

    testWidgets('a new user sees empty fields and can go on', (tester) async {
      serverHas(const Right(_newUser));
      await pumpInfo(tester);
      expect(find.text('New User'), findsNothing);
      await tapSave(tester, const Locale('en'));
      expect(find.text('contacts question'), findsOneWidget);
    });

    testWidgets('an offline user can retry, and can go on', (tester) async {
      const locale = Locale('en');
      serverHas(const Left(_offline));
      await pumpInfo(tester);
      expect(find.text(tr(locale, 'profile_error_offline')), findsOneWidget);
      expect(find.byType(TextField), findsNothing);

      serverHas(const Right(_sara));
      await tester.tap(find.text(tr(locale, 'profile_retry')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Sara Ali'), findsOneWidget);
    });

    testWidgets('a refresh does not undo what the user typed', (tester) async {
      const locale = Locale('en');
      serverHas(const Right(_sara));
      await pumpInfo(tester);
      await tester.enterText(field(locale, 'profile_name_hint'), 'Mona');

      serverHas(
        const Right(
          UserProfile(id: 'u1', name: 'Sara', bio: 'New bio', ciroId: 'sara_1'),
        ),
      );
      await profile.load();
      await tester.pump();

      expect(find.text('Mona'), findsOneWidget);
      expect(find.text('New bio'), findsOneWidget);
    });

    for (final locale in kLocales) {
      testWidgets('the 15-day rule names the date ($locale)', (tester) async {
        serverHas(const Right(_sara));
        when(() => repository.changeCiroId('mona')).thenAnswer(
          (_) async => const Left(
            ServerFailure(
              'raw backend text',
              code: 'CIRO_ID_CHANGE_TOO_SOON',
              statusCode: 409,
              data: {'nextChangeAt': '2027-01-05T10:00:00.000Z'},
            ),
          ),
        );
        await pumpInfo(tester, locale: locale, textScale: 2);
        await tester.enterText(field(locale, 'profile_ciro_id_label'), 'mona');
        await tapSave(tester, locale);

        final prefix = tr(locale, 'profile_ciro_id_too_soon').split('{')[0];
        expect(find.textContaining(prefix), findsOneWidget);
        expect(find.textContaining('{date}'), findsNothing);
        expect(find.textContaining('raw backend'), findsNothing);
        expect(find.text('contacts question'), findsNothing);
        expectNoOverflow(tester);
        expectDirection(tester, locale);
      });
    }
  });

  group('ProfileMainView', () {
    setUp(registerMinutesShop);

    testWidgets('sells translation minutes only while there are packages', (
      tester,
    ) async {
      const locale = Locale('en');
      serverHas(const Right(_sara));
      final shop = registerMinutesShop(kMinutesPackages);
      await pumpUi(
        tester,
        const ProfileMainView(),
        height: 2600,
        providers: [
          BlocProvider<ProfileCubit>.value(value: profile),
          BlocProvider<ParentWalletCubit>.value(
            value: stub(_Wallet(), const ParentWalletState(loaded: true)),
          ),
        ],
        extraRoutes: {
          AppRouterName.buyMinutes: (_) => const Text('buy minutes page'),
        },
      );
      final row = find.text(tr(locale, 'buy_minutes.profile_title'));
      expect(row, findsOneWidget);

      shop.emit(const []);
      await tester.pump();
      expect(row, findsNothing);

      shop.emit(kMinutesPackages);
      await tester.pump();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.text('buy minutes page'), findsOneWidget);
    });

    for (final locale in kLocales) {
      testWidgets('shows the server data ($locale)', (tester) async {
        AppConstants.moneyFeatures = false;
        addTearDown(() => AppConstants.moneyFeatures = true);
        serverHas(const Right(_sara));
        await pumpUi(
          tester,
          const ProfileMainView(),
          locale: locale,
          height: 2600,
          providers: [BlocProvider<ProfileCubit>.value(value: profile)],
        );

        expect(find.text('Sara Ali'), findsOneWidget);
        expect(find.text('sara_1'), findsOneWidget);
        expect(find.text('80%'), findsOneWidget);
        expect(find.text('SA'), findsOneWidget);
        // The wallet is one of the money features, which are off.
        expect(find.byType(WalletCard), findsNothing);
        // Hidden until a backend has them: cards, payments history, billing
        // info, bank account and identity verification.
        for (final icon in [
          Icons.credit_card_outlined,
          Icons.payments_outlined,
          Icons.receipt_long_outlined,
          Icons.account_balance_outlined,
          Icons.badge_outlined,
        ]) {
          expect(find.byIcon(icon), findsNothing);
        }
        expectNoOverflow(tester);
        expectDirection(tester, locale);
      });
    }

    testWidgets('shows the wallet with the money features', (tester) async {
      serverHas(const Right(_sara));
      await pumpUi(
        tester,
        const ProfileMainView(),
        height: 2600,
        providers: [
          BlocProvider<ProfileCubit>.value(value: profile),
          BlocProvider<ParentWalletCubit>.value(
            value: stub(
              _Wallet(),
              const ParentWalletState(
                loaded: true,
                wallet: ParentWallet(accountId: 'w1', balance: Money(1245050)),
              ),
            ),
          ),
        ],
      );
      expect(find.textContaining('12,450.50'), findsOneWidget);
    });

    testWidgets('the settings stay reachable when nothing loads', (
      tester,
    ) async {
      const locale = Locale('en');
      serverHas(const Left(_offline));
      await pumpUi(
        tester,
        const ProfileMainView(),
        height: 2600,
        providers: [
          BlocProvider<ProfileCubit>.value(value: profile),
          BlocProvider<ParentWalletCubit>.value(
            value: stub(
              _Wallet(),
              const ParentWalletState(loaded: true, errorCode: 'OFFLINE'),
            ),
          ),
        ],
      );
      expect(find.text(tr(locale, 'profile_retry')), findsOneWidget);
      expect(find.text(tr(locale, 'profile_logout')), findsOneWidget);
      expectNoOverflow(tester);
    });
  });

  group('QrCodeScreen', () {
    const locale = Locale('en');

    Future<void> pumpQr(WidgetTester tester, {String scanned = ''}) => pumpUi(
      tester,
      const QrCodeScreen(),
      providers: [BlocProvider<ProfileCubit>.value(value: profile)],
      extraRoutes: {
        AppRouterName.scanCiroId: (_) => CiroIdScanPage(
          scannerBuilder: (onDetect) => TextButton(
            onPressed: () => onDetect(scanned),
            child: const Text('fake camera'),
          ),
        ),
        AppRouterName.profileLink: (context) =>
            Scaffold(body: Text('opened ${GoRouterState.of(context).uri}')),
      },
    );

    Future<void> scan(WidgetTester tester) async {
      await tester.tap(find.text(tr(locale, 'profile_scan_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('fake camera'));
      await tester.pumpAndSettle();
    }

    /// Whether the code on screen holds [link]. The widget keeps its data
    /// private, so this draws [link] the same way and compares the pixels.
    Future<bool> shows(WidgetTester tester, String link) async {
      // The code is painted once the logo inside it has loaded.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
      final shown = tester
          .widgetList<CustomPaint>(
            find.descendant(
              of: find.byType(QrImageView),
              matching: find.byType(CustomPaint),
            ),
          )
          .map((paint) => paint.painter)
          .whereType<QrPainter>()
          .single;
      final expected = QrPainter(
        data: link,
        version: QrVersions.auto,
        gapless: shown.gapless,
        eyeStyle: shown.eyeStyle,
        dataModuleStyle: shown.dataModuleStyle,
        embeddedImage: shown.embeddedImage,
        embeddedImageStyle: shown.embeddedImageStyle,
      );
      final pixels = await tester.runAsync(
        () async => [
          for (final painter in [shown, expected])
            (await painter.toImageData(240))!.buffer.asUint8List(),
        ],
      );
      return listEquals(pixels!.first, pixels.last);
    }

    testWidgets('without a Ciro ID there is no code to share', (tester) async {
      serverHas(const Right(_newUser));
      await pumpQr(tester);
      expect(find.byType(QrImageView), findsNothing);
      expect(find.text(tr(locale, 'profile_qr_no_ciro_id')), findsOneWidget);
    });

    testWidgets('a new Ciro ID redraws the code', (tester) async {
      serverHas(const Right(_sara));
      await pumpQr(tester);
      expect(await shows(tester, _sara.profileLink), isTrue);

      const newLink = 'https://ciro.app/u/mona/00000000aa';
      when(() => repository.changeCiroId('mona')).thenAnswer(
        (_) async => const Right(
          UserProfile(
            id: 'u1',
            name: 'Sara Ali',
            ciroId: 'mona',
            profileLink: newLink,
          ),
        ),
      );
      await profile.changeCiroId('mona');
      await tester.pump();
      expect(find.text('mona'), findsOneWidget);
      expect(await shows(tester, newLink), isTrue);
      expect(await shows(tester, _sara.profileLink), isFalse);
    });

    testWidgets('it asks for the latest link every time it opens', (
      tester,
    ) async {
      serverHas(const Right(_sara));
      await profile.load();
      await pumpQr(tester);
      verify(repository.fetchProfile).called(2);
    });

    testWidgets('a stored profile has no code until the server answers', (
      tester,
    ) async {
      when(repository.cachedProfile).thenAnswer((_) async => _saraStored);
      serverHas(const Left(_offline));
      await pumpQr(tester);
      expect(find.text('sara_1'), findsOneWidget);
      expect(find.byType(QrImageView), findsNothing);
      expect(find.text(tr(locale, 'profile_error_offline')), findsOneWidget);

      serverHas(const Right(_sara));
      await tester.tap(find.text(tr(locale, 'profile_retry')));
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsOneWidget);
    });

    testWidgets('a foreign code keeps the scanner open', (tester) async {
      serverHas(const Right(_sara));
      await pumpQr(tester, scanned: 'ciro://contact/ali');
      await scan(tester);
      expect(find.text(tr(locale, 'profile_qr_not_ciro')), findsOneWidget);
      expect(find.text('fake camera'), findsOneWidget);
    });

    testWidgets('a profile link opens in place of the scanner', (tester) async {
      serverHas(const Right(_sara));
      await pumpQr(tester, scanned: 'https://ciro.app/u/ali/3f9a2b7c1d');
      await scan(tester);
      expect(find.text('opened /u/ali/3f9a2b7c1d'), findsOneWidget);

      GoRouter.of(tester.element(find.textContaining('opened'))).pop();
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsOneWidget);
    });
  });

  group('ProfileLinkPage', () {
    const code = '3f9a2b7c1d';

    void linkOpens(Either<Failure, PublicProfile> answer) => when(
      () => repository.findByProfileLink('ali', code),
    ).thenAnswer((_) async => answer);

    Future<void> pumpLink(
      WidgetTester tester, {
      Locale locale = const Locale('en'),
      double textScale = 1,
      ChatCubit? chat,
    }) async {
      final lookup = CiroIdLookupCubit(repository);
      addTearDown(lookup.close);
      await lookup.find('ali', code);
      await pumpUi(
        tester,
        ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, _) => const ProfileLinkPage(ciroId: 'ali', code: code),
        ),
        locale: locale,
        textScale: textScale,
        providers: [
          BlocProvider<ProfileCubit>.value(value: profile),
          BlocProvider<CiroIdLookupCubit>.value(value: lookup),
          if (chat != null) BlocProvider<ChatCubit>.value(value: chat),
        ],
        extraRoutes: {
          AppRouterName.home: (_) => const Scaffold(body: Text('home')),
          AppRouterName.chatRoom: (context) => Scaffold(
            body: Text(
              'chat ${(GoRouterState.of(context).extra! as ChatSession).id}',
            ),
          ),
        },
      );
    }

    const ali = PublicProfile(
      id: 'u2',
      name: 'Ali',
      ciroId: 'ali',
      bio: 'Hello there',
    );

    for (final locale in kLocales) {
      testWidgets('shows who it is ($locale)', (tester) async {
        linkOpens(const Right(ali));
        await pumpLink(tester, locale: locale, textScale: 2);
        expect(find.text('Ali'), findsOneWidget);
        expect(find.text('Hello there'), findsOneWidget);
        expect(find.text(tr(locale, 'profile_user_message')), findsOneWidget);
        expect(find.text(tr(locale, 'profile_qr_own_code')), findsNothing);
        expectNoOverflow(tester);
        expectDirection(tester, locale);
      });

      testWidgets('a link that is no longer valid says so ($locale)', (
        tester,
      ) async {
        linkOpens(const Left(ServerFailure('User not found', statusCode: 404)));
        await pumpLink(tester, locale: locale);
        expect(find.text(tr(locale, 'profile_user_not_found')), findsOneWidget);
        expect(find.text(tr(locale, 'profile_retry')), findsNothing);
        expect(find.text('User not found'), findsNothing);
        expectNoOverflow(tester);
      });
    }

    testWidgets('offline, it can be tried again', (tester) async {
      const locale = Locale('en');
      linkOpens(const Left(_offline));
      await pumpLink(tester);
      expect(find.text(tr(locale, 'profile_error_offline')), findsOneWidget);

      linkOpens(const Right(ali));
      await tester.tap(find.text(tr(locale, 'profile_retry')));
      await tester.pumpAndSettle();
      expect(find.text('Ali'), findsOneWidget);
    });

    testWidgets('my own link offers no chat with myself', (tester) async {
      const locale = Locale('en');
      serverHas(const Right(_sara));
      await profile.load();
      linkOpens(
        const Right(PublicProfile(id: 'u1', name: 'Sara Ali', ciroId: 'ali')),
      );
      await pumpLink(tester);
      expect(find.text(tr(locale, 'profile_qr_own_code')), findsOneWidget);
      expect(find.text(tr(locale, 'profile_user_message')), findsNothing);
      expect(
        find.text(tr(locale, 'profile_user_view_profile')),
        findsOneWidget,
      );
    });

    testWidgets('Message opens the chat, or says why not', (tester) async {
      const locale = Locale('en');
      linkOpens(const Right(ali));
      final chat = stub(_Chat(), ChatInitial());
      when(() => chat.resolvePrivateRoom('u2')).thenAnswer((_) async => null);
      await pumpLink(tester, chat: chat);

      final message = find.text(tr(locale, 'profile_user_message'));
      await tester.tap(message);
      await tester.pumpAndSettle();
      expect(find.text(tr(locale, 'profile_user_chat_failed')), findsOneWidget);

      when(() => chat.resolvePrivateRoom('u2')).thenAnswer((_) async => _room);
      await tester.tap(message);
      await tester.pumpAndSettle();
      expect(find.text('chat r1'), findsOneWidget);
    });

    testWidgets('back goes home when the link opened the app', (tester) async {
      linkOpens(const Right(ali));
      await pumpLink(tester);
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });
  });

  group('the contacts switch', () {
    const locale = Locale('en');
    late _Contacts contacts;
    late _Chat chat;

    setUp(() {
      contacts = _Contacts();
      getIt.registerSingleton<ContactsService>(contacts);
      registerConsent(FakeConsent(given: false));
      addTearDown(() => getIt.unregister<ContactsService>());
      chat = stub<_Chat, ChatState>(_Chat(), ChatInitial());
    });

    bool isOn(WidgetTester tester) =>
        tester.widget<Switch>(find.byType(Switch).first).value;

    Future<void> open(WidgetTester tester, {required bool allowed}) async {
      when(contacts.isAllowed).thenAnswer((_) async => allowed);
      when(repository.fetchPrivacy).thenAnswer(
        (_) async => const Right(
          PrivacySettings(
            lastSeen: PrivacyAudience.contacts,
            profilePhoto: PrivacyAudience.contacts,
            about: PrivacyAudience.contacts,
            status: PrivacyAudience.contacts,
          ),
        ),
      );
      final cubit = PrivacyCubit(repository);
      addTearDown(cubit.close);
      await cubit.load();
      await pumpUi(
        tester,
        const PrivacyScreen(),
        providers: [
          BlocProvider<PrivacyCubit>.value(value: cubit),
          BlocProvider<ChatCubit>.value(value: chat),
        ],
        extraRoutes: {
          AppRouterName.contactsAccess: (_) =>
              const Scaffold(body: Text('contacts question')),
        },
      );
    }

    testWidgets('on asks first', (tester) async {
      await open(tester, allowed: false);
      expect(isOn(tester), isFalse);
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(find.text('contacts question'), findsOneWidget);
    });

    testWidgets('off forgets the contacts', (tester) async {
      await open(tester, allowed: true);
      expect(isOn(tester), isTrue);
      when(chat.forgetContacts).thenAnswer((_) async {
        when(contacts.isAllowed).thenAnswer((_) async => false);
        return true;
      });
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(isOn(tester), isFalse);
    });

    testWidgets('stays on and says so without the server', (tester) async {
      await open(tester, allowed: true);
      when(chat.forgetContacts).thenAnswer((_) async => false);
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(isOn(tester), isTrue);
      expect(find.text(tr(locale, 'contacts.sync_off_failed')), findsOneWidget);
    });
  });

  for (final locale in kLocales) {
    testWidgets(
      'the translation switch asks, and takes back at once: $locale',
      (tester) async {
        final contacts = _Contacts();
        when(contacts.isAllowed).thenAnswer((_) async => false);
        getIt.registerSingleton<ContactsService>(contacts);
        addTearDown(() => getIt.unregister<ContactsService>());
        final consent = FakeConsent(given: false);
        registerConsent(consent);
        const everyone = PrivacyAudience.everyone;
        when(repository.fetchPrivacy).thenAnswer(
          (_) async => const Right(
            PrivacySettings(
              lastSeen: everyone,
              profilePhoto: everyone,
              about: everyone,
              status: everyone,
            ),
          ),
        );
        final cubit = PrivacyCubit(repository);
        addTearDown(cubit.close);
        await cubit.load();
        await pumpUi(
          tester,
          const PrivacyScreen(),
          providers: [BlocProvider<PrivacyCubit>.value(value: cubit)],
          locale: locale,
          textScale: 2,
          height: 4000,
        );
        expect(
          find.text(tr(locale, 'translation_consent.allow_switch_note')),
          findsOneWidget,
        );

        Future<void> tapSwitch() async {
          await tester.tap(find.byType(Switch).last);
          await tester.pumpAndSettle();
        }

        Future<void> answer(String key) async {
          await tester.tap(find.text(tr(locale, 'translation_consent.$key')));
          await tester.pumpAndSettle();
        }

        bool isOn() => tester.widget<Switch>(find.byType(Switch).last).value;

        expect(isOn(), isFalse);
        await tapSwitch();
        await answer('refuse');
        expect(isOn(), isFalse);
        await tapSwitch();
        await answer('allow');
        expect(isOn(), isTrue);
        expect(consent.given.value, isTrue);
        await tapSwitch();
        expect(isOn(), isFalse);
        expect(consent.given.value, isFalse);
        expectNoOverflow(tester);
      },
    );
  }

  testWidgets('PrivacyScreen puts a refused value back and says so', (
    tester,
  ) async {
    const locale = Locale('en');
    final contacts = _Contacts();
    when(contacts.isAllowed).thenAnswer((_) async => false);
    getIt.registerSingleton<ContactsService>(contacts);
    registerConsent(FakeConsent(given: false));
    addTearDown(() => getIt.unregister<ContactsService>());
    const settings = PrivacySettings(
      lastSeen: PrivacyAudience.contacts,
      profilePhoto: PrivacyAudience.contacts,
      about: PrivacyAudience.contacts,
      status: PrivacyAudience.contacts,
    );
    when(
      repository.fetchPrivacy,
    ).thenAnswer((_) async => const Right(settings));
    when(
      () => repository.updatePrivacy(
        PrivacyField.profilePhoto,
        PrivacyAudience.nobody,
      ),
    ).thenAnswer((_) async => const Left(_offline));
    final cubit = PrivacyCubit(repository);
    addTearDown(cubit.close);
    await cubit.load();
    await pumpUi(
      tester,
      const PrivacyScreen(),
      providers: [BlocProvider<PrivacyCubit>.value(value: cubit)],
    );

    await tester.tap(find.text(tr(locale, 'privacy_profile_photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr(locale, 'privacy_no_one')));
    await tester.pumpAndSettle();

    expect(find.text(tr(locale, 'privacy_no_one')), findsNothing);
    expect(find.text(tr(locale, 'privacy_my_contacts')), findsNWidgets(4));
    expect(find.text(tr(locale, 'profile_error_offline')), findsOneWidget);
  });

  group('VerifyNewPhoneNumberScreen', () {
    Object? popped;

    Future<void> open(WidgetTester tester, List<ChangePhoneState> next) async {
      popped = 'still open';
      final cubit = _ChangePhone();
      whenListen(
        cubit,
        Stream.fromIterable(next),
        initialState: const ChangePhoneState(),
      );
      await pumpUi(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              popped = await context.push('/verify');
            },
            child: const Text('open'),
          ),
        ),
        scaffold: true,
        extraRoutes: {
          '/verify': (_) => ScreenUtilInit(
            designSize: const Size(390, 844),
            builder: (_, _) => BlocProvider<ChangePhoneCubit>.value(
              value: cubit,
              child: const VerifyNewPhoneNumberScreen(phoneNumber: '+2010'),
            ),
          ),
        },
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    ChangePhoneState failed(ChangePhoneError error) =>
        ChangePhoneState(status: ChangePhoneStatus.failed, error: error);

    testWidgets('success pops with true', (tester) async {
      await open(tester, const [
        ChangePhoneState(status: ChangePhoneStatus.changed),
      ]);
      expect(popped, isTrue);
    });

    testWidgets('a number in use goes back to the number', (tester) async {
      await open(tester, [failed(ChangePhoneError.numberInUse)]);
      expect(popped, isNull);
      expect(
        find.text(tr(const Locale('en'), 'profile_change_phone_in_use')),
        findsOneWidget,
      );
    });

    testWidgets('a wrong code stays and says so', (tester) async {
      await open(tester, [failed(ChangePhoneError.invalidCode)]);
      expect(popped, 'still open');
      expect(find.byType(Pinput), findsOneWidget);
      expect(
        find.text(tr(const Locale('en'), 'profile_verify_phone_invalid')),
        findsOneWidget,
      );
    });
  });

  test('initialsOf', () {
    expect(initialsOf('sara ali omar'), 'SA');
    expect(initialsOf('  Mona '), 'M');
    expect(initialsOf('أحمد محمد'), 'أم');
    expect(initialsOf('😀 x'), '😀X');
    expect(initialsOf(''), '');
  });

  test('every profile, privacy and notification key exists in both files', () {
    Map<String, dynamic> read(String code) =>
        jsonDecode(File('assets/translations/$code.json').readAsStringSync())
            as Map<String, dynamic>;
    final en = read('en');
    final ar = read('ar');
    final used = RegExp(r"'((?:profile|privacy|notif)_[a-z0-9_]+)'");
    final keys = {
      for (final file in [
        File('lib/main.dart'),
        ...Directory('lib/features/profile')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart')),
      ])
        for (final match in used.allMatches(file.readAsStringSync()))
          match.group(1)!,
    };
    expect(keys, isNotEmpty);
    expect(keys.where((k) => !en.containsKey(k)), isEmpty);
    expect(keys.where((k) => !ar.containsKey(k)), isEmpty);
  });
}
