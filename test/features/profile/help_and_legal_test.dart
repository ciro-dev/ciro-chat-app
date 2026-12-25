import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/theme/app_constants.dart';
import 'package:ciro_chat_app/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:ciro_chat_app/features/auth/presentation/pages/mobile_number_screen.dart';
import 'package:ciro_chat_app/features/profile/presentation/pages/help_feedback_screen.dart';
import 'package:ciro_chat_app/features/profile/presentation/pages/legal_page.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../../support/phone_permissions.dart';
import '../family_allowance/presentation/ui_test_helpers.dart';

class _Auth extends MockCubit<AuthState> implements AuthCubit {}

class _Launcher extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  _Launcher({required this.hasEmailApp});

  final bool hasEmailApp;
  final opened = <Uri>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add(Uri.parse(url));
    return hasEmailApp;
  }
}

void main() {
  setUpAll(() async {
    await initUiTests();
    PackageInfo.setMockInitialValues(
      appName: 'Ciro',
      packageName: 'com.cirochat.app',
      version: '1.2.3',
      buildNumber: '45',
      buildSignature: '',
    );
  });

  for (final locale in kLocales) {
    for (final text in LegalText.values) {
      testWidgets('${text.name} shows every section ($locale)', (tester) async {
        await pumpUi(
          tester,
          LegalPage(text),
          locale: locale,
          textScale: 2,
          height: 20000,
        );
        expectHealthyScreen(tester, locale);
        for (var i = 1; i <= text.sections; i++) {
          final title = tr(locale, '${text.prefix}_sec${i}_title');
          expect(find.text(title), findsOneWidget, reason: title);
        }
        expect(find.textContaining(AppConstants.supportEmail), findsOneWidget);
        expect(find.textContaining(RegExp(r'[{}]')), findsNothing);
      });
    }

    testWidgets('the login names both texts and asks for nothing ($locale)', (
      tester,
    ) async {
      final phone = PhonePermissions();
      final auth = stub<_Auth, AuthState>(_Auth(), const AuthInitial());
      await pumpUi(
        tester,
        ScreenUtilInit(
          designSize: const Size(375, 812),
          builder: (_, _) => const MobileNumberScreen(),
        ),
        locale: locale,
        providers: [BlocProvider<AuthCubit>.value(value: auth)],
      );
      expect(phone.asked, isEmpty);

      final accept = tester.widget<Text>(
        find.descendant(
          of: find.byType(AcceptTermsText),
          matching: find.byType(Text),
        ),
      );
      final links = [
        for (final span
            in (accept.textSpan! as TextSpan).children!.cast<TextSpan>())
          if (span.recognizer != null) span,
      ];
      expect(links.map((s) => s.text), [
        tr(locale, 'help_terms_service'),
        tr(locale, 'help_privacy_policy'),
      ]);
      (links.last.recognizer! as TapGestureRecognizer).onTap!();
      await tester.pumpAndSettle();
      expect(find.text(tr(locale, 'privacy_sec1_title')), findsOneWidget);
    });
  }

  group('HelpFeedbackScreen', () {
    const locale = Locale('en');

    Future<_Launcher> open(
      WidgetTester tester, {
      bool hasEmailApp = true,
    }) async {
      final launcher = _Launcher(hasEmailApp: hasEmailApp);
      final before = UrlLauncherPlatform.instance;
      UrlLauncherPlatform.instance = launcher;
      addTearDown(() => UrlLauncherPlatform.instance = before);
      await pumpUi(tester, const HelpFeedbackScreen());
      return launcher;
    }

    testWidgets('a problem becomes an email to the support', (tester) async {
      final launcher = await open(tester);
      expect(
        find.text(tr(locale, 'help_version', args: {'version': '1.2.3 (45)'})),
        findsOneWidget,
      );
      await tester.tap(find.text(tr(locale, 'help_report_problem')));
      await tester.pumpAndSettle();

      final mail = launcher.opened.single;
      expect(mail.scheme, 'mailto');
      expect(mail.path, AppConstants.supportEmail);
      expect(mail.query, isNot(contains('+')));
      expect(mail.queryParameters['subject'], 'Ciro: Report a Problem');
      expect(mail.queryParameters['body'], contains('1.2.3 (45)'));
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('without an email app the address is copied', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      await open(tester, hasEmailApp: false);
      await tester.tap(find.text(tr(locale, 'help_contact_us')));
      await tester.pumpAndSettle();
      expect(copied, AppConstants.supportEmail);
      expect(find.textContaining(AppConstants.supportEmail), findsOneWidget);
    });
  });
}
