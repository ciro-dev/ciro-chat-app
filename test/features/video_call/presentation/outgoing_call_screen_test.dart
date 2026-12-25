import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/routing/app_router.dart';
import 'package:ciro_chat_app/features/video_call/presentation/bloc/call_cubit.dart';
import 'package:ciro_chat_app/features/video_call/presentation/pages/outgoing_call_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _Calls extends MockCubit<CallState> implements CallCubit {}

void main() {
  testWidgets('a microphone turned off while it rings stays off in the call', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final states = StreamController<CallState>.broadcast();
    addTearDown(states.close);
    final calls = _Calls();
    whenListen(
      calls,
      states.stream,
      initialState: const CallOutgoing(
        targetUserId: '+966501234567',
        targetName: 'Ali Omar',
        isVideo: false,
      ),
    );
    Map<String, dynamic>? opened;
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        builder: (_, _) => BlocProvider<CallCubit>.value(
          value: calls,
          child: MaterialApp.router(
            routerConfig: GoRouter(
              routes: [
                GoRoute(
                  path: '/',
                  builder: (_, _) => const OutgoingCallScreen(
                    contactName: 'Ali Omar',
                    avatarUrl: '',
                  ),
                ),
                GoRoute(
                  path: AppRouterName.videoCall,
                  builder: (_, state) {
                    opened = state.extra as Map<String, dynamic>;
                    return const SizedBox();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.mic_none));
    states.add(
      const CallActive(
        chatRoomId: 'call_A_B',
        contactName: 'Ali Omar',
        livekitUrl: 'wss://example.invalid',
        livekitToken: 't',
        isVideo: false,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(opened, containsPair('startMuted', true));
    expect(opened, containsPair('startWithCamera', false));
  });
}
