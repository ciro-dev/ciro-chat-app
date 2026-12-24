import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/core/network/socket_service.dart';
import 'package:ciro_chat_app/core/routing/app_router.dart';
import 'package:ciro_chat_app/features/chat/presentation/pages/chat_list_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../family_allowance/presentation/ui_test_helpers.dart';

class _MockSocketService extends Mock implements SocketService {}

void main() {
  setUpAll(initUiTests);

  Future<void> pump(WidgetTester tester, Locale locale, {double width = 320}) =>
      pumpUi(
        tester,
        const ScreenUtilInit(
          designSize: Size(390, 844),
          child: Scaffold(appBar: _ChatsAppBar()),
        ),
        locale: locale,
        width: width,
        extraRoutes: {
          AppRouterName.talkTranslate: (_) => const Text('talk'),
          AppRouterName.fuelHome: (_) => const Text('fuel'),
          AppRouterName.contacts: (_) => const Text('contacts'),
        },
      );

  setUp(() {
    final socket = _MockSocketService();
    when(
      () => socket.isConnectedNotifier,
    ).thenAnswer((_) => ValueNotifier(false));
    getIt.registerSingleton<SocketService>(socket);
    addTearDown(() => getIt.unregister<SocketService>());
  });

  for (final locale in kLocales) {
    testWidgets('three buttons fit a small phone in $locale', (tester) async {
      await pump(tester, locale);
      expectNoOverflow(tester);
      for (final (key, page) in [
        ('talk_translate.title', 'talk'),
        ('fuel.common.title', 'fuel'),
        ('chats_new', 'contacts'),
      ]) {
        final button = find.byTooltip(tr(locale, key));
        expect(tester.getSize(button).shortestSide, greaterThanOrEqualTo(44));
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.text(page), findsOneWidget);
        Navigator.of(tester.element(find.text(page))).pop();
        await tester.pumpAndSettle();
      }
    });
  }
}

class _ChatsAppBar extends StatelessWidget implements PreferredSizeWidget {
  const _ChatsAppBar();

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) => AppBar(
    titleSpacing: 0,
    title: const FittedBox(fit: BoxFit.scaleDown, child: ChatListAppBar()),
    actions: const [ChatsTopBarActions()],
  );
}
