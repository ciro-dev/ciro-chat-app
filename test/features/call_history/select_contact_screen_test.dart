import 'package:ciro_chat_app/core/routing/app_router.dart';
import 'package:ciro_chat_app/features/call_history/presentation/pages/select_contact_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';

import '../family_allowance/presentation/ui_test_helpers.dart';

void main() {
  setUpAll(initUiTests);

  Future<void> pump(WidgetTester tester, Locale locale) => pumpUi(
    tester,
    ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, __) => const SelectContactScreen(),
    ),
    locale: locale,
    extraRoutes: {
      AppRouterName.newContact: (_) => const Scaffold(body: Text('new')),
      AppRouterName.dialpad: (_) => const Scaffold(body: Text('dialpad')),
    },
  );

  for (final locale in kLocales) {
    testWidgets(
      'lists no invented contacts, only the two actions (${locale.languageCode})',
      (tester) async {
        await pump(tester, locale);
        expect(find.byType(ListTile), findsNWidgets(2));
        expect(
          find.text(tr(locale, 'calls_select_new_contact')),
          findsOneWidget,
        );
        expect(find.textContaining('261'), findsNothing);
        expectNoOverflow(tester);
        expectDirection(tester, locale);
      },
    );

    testWidgets('Call a number opens the dialpad (${locale.languageCode})', (
      tester,
    ) async {
      await pump(tester, locale);
      await tester.tap(find.text(tr(locale, 'calls_select_call_number')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('dialpad'), findsOneWidget);
    });
  }
}
