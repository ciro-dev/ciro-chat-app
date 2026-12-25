import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/routing/app_router.dart';
import 'package:ciro_chat_app/features/chat/presentation/widgets/call_overlay.dart';
import 'package:ciro_chat_app/features/video_call/presentation/bloc/call_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _MockCallCubit extends MockCubit<CallState> implements CallCubit {}

/// The user answered while the app was closed (P17): the start page still
/// shows, and it replaces every page above it when it is done.
void main() {
  const active = CallActive(
    livekitToken: 'tok',
    livekitUrl: 'wss://lk',
    contactName: 'Anna',
    isVideo: false,
  );

  Future<GoRouter> pumpApp(
    WidgetTester tester,
    CallState first,
    Stream<CallState> states,
  ) async {
    final cubit = _MockCallCubit();
    whenListen(cubit, states, initialState: first);
    final router = GoRouter(
      navigatorKey: globalNavigatorKey,
      initialLocation: AppRouterName.splash,
      routes: [
        for (final (path, text) in [
          (AppRouterName.splash, 'start'),
          (AppRouterName.home, 'home'),
          (AppRouterName.videoCall, 'call'),
        ])
          GoRoute(path: path, builder: (_, _) => Text(text)),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      BlocProvider<CallCubit>.value(
        value: cubit,
        child: CallOverlay(child: MaterialApp.router(routerConfig: router)),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('a call that already runs opens after the start page', (
    tester,
  ) async {
    final router = await pumpApp(tester, active, const Stream.empty());
    expect(find.text('start'), findsOneWidget);

    router.go(AppRouterName.home);
    await tester.pumpAndSettle();
    expect(find.text('call'), findsOneWidget);

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('a call that ended meanwhile does not open', (tester) async {
    final states = StreamController<CallState>.broadcast();
    addTearDown(states.close);
    final router = await pumpApp(tester, active, states.stream);
    states.add(const CallEnded());
    await tester.pumpAndSettle();

    router.go(AppRouterName.home);
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });
}
