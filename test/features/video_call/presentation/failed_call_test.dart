import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/routing/app_router.dart';
import 'package:ciro_chat_app/features/chat/presentation/widgets/call_overlay.dart';
import 'package:ciro_chat_app/features/video_call/presentation/bloc/call_cubit.dart';
import 'package:ciro_chat_app/features/video_call/presentation/pages/outgoing_call_screen.dart';
import 'package:easy_localization/easy_localization.dart'
    hide TextDirection, tr;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../family_allowance/presentation/ui_test_helpers.dart';

class _MockCallCubit extends MockCubit<CallState> implements CallCubit {}

/// A call that never connects closes the calling screen, and only that one,
/// and says why.
void main() {
  setUpAll(initUiTests);

  Future<StreamController<CallState>> pumpApp(
    WidgetTester tester,
    Locale locale,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final states = StreamController<CallState>.broadcast();
    addTearDown(states.close);
    final cubit = _MockCallCubit();
    whenListen(cubit, states.stream, initialState: const CallIdle());
    final router = GoRouter(
      navigatorKey: globalNavigatorKey,
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () => context.push('/from'),
              child: const Text('first screen'),
            ),
          ),
        ),
        GoRoute(
          path: '/from',
          builder: (_, __) => const Scaffold(body: Text('call started here')),
        ),
        GoRoute(
          path: AppRouterName.outgoingCall,
          builder: (_, __) =>
              const OutgoingCallScreen(contactName: 'Sara Ali', avatarUrl: ''),
        ),
      ],
    );
    await tester.runAsync(() async {
      await tester.pumpWidget(
        EasyLocalization(
          supportedLocales: kLocales,
          path: 'assets/translations',
          startLocale: locale,
          child: BlocProvider<CallCubit>.value(
            value: cubit,
            child: ScreenUtilInit(
              designSize: const Size(390, 844),
              builder: (_, __) => CallOverlay(
                child: Builder(
                  builder: (context) => MaterialApp.router(
                    routerConfig: router,
                    locale: context.locale,
                    supportedLocales: context.supportedLocales,
                    localizationsDelegates: context.localizationDelegates,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    await tester.tap(find.text('first screen'));
    await tester.pumpAndSettle();
    return states;
  }

  const reasons = {
    'user_not_found': 'calls_not_on_ciro',
    'target_offline': 'calls_unavailable',
    'not_a_participant': 'calls_group_unavailable',
    'target_busy': 'calls_line_busy',
    'too_many_calls': 'calls_too_many',
    'no_answer': 'calls_no_answer',
    'call_error': 'calls_failed',
  };
  for (final locale in kLocales) {
    for (final MapEntry(key: reason, value: message) in reasons.entries) {
      testWidgets('$reason (${locale.languageCode})', (tester) async {
        final states = await pumpApp(tester, locale);
        states.add(
          const CallOutgoing(
            targetUserId: '+966501234567',
            targetName: 'Sara Ali',
            isVideo: false,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(OutgoingCallScreen), findsOneWidget);

        states.add(CallEnded(reason: reason));
        // Not pumpAndSettle: that would wait until the message is gone.
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }

        expect(tester.takeException(), isNull);
        expect(find.byType(OutgoingCallScreen), findsNothing);
        expect(find.text('call started here'), findsOneWidget);
        expect(find.text(tr(locale, message)), findsOneWidget);
      });
    }
  }
}
