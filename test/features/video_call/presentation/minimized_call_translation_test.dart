import 'dart:async';
import 'dart:collection';

import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/core/routing/app_router.dart';
import 'package:ciro_chat_app/core/services/audio_route_service.dart';
import 'package:ciro_chat_app/core/services/call_audio_session_service.dart';
import 'package:ciro_chat_app/features/translation/presentation/bloc/translation_cubit.dart';
import 'package:ciro_chat_app/features/translation/presentation/bloc/translation_state.dart';
import 'package:ciro_chat_app/features/video_call/presentation/bloc/call_cubit.dart';
import 'package:ciro_chat_app/features/video_call/presentation/widgets/minimized_call.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:mocktail/mocktail.dart';

import '../../payment/minutes_shop_stub.dart';

class _MockRoom extends Mock implements Room {}

class _MockCallCubit extends MockCubit<CallState> implements CallCubit {}

class _MockTranslationCubit extends MockCubit<TranslationState>
    implements TranslationCubit {}

class _MockAudioSession extends Mock implements CallAudioSessionService {}

class _MockAudioRoute extends Mock implements AudioRouteService {}

void main() {
  late _MockRoom room;
  late _MockCallCubit calls;
  late StreamController<CallState> callStates;
  late _MockTranslationCubit translation;
  late StreamController<TranslationSideEvent> events;
  late ValueNotifier<bool> ownVoice;
  Map<String, dynamic>? restored;

  setUp(() async {
    room = _MockRoom();
    when(
      () => room.createListener(),
    ).thenAnswer((_) => EventsListener<RoomEvent>(EventsEmitter<RoomEvent>()));
    when(() => room.remoteParticipants).thenReturn(UnmodifiableMapView({}));
    when(() => room.disconnect()).thenAnswer((_) async {});

    calls = _MockCallCubit();
    callStates = StreamController<CallState>.broadcast();
    whenListen(calls, callStates.stream, initialState: CallIdle());

    translation = _MockTranslationCubit();
    events = StreamController<TranslationSideEvent>.broadcast();
    when(() => translation.sideEvents).thenAnswer((_) => events.stream);
    ownVoice = ValueNotifier(false);
    when(() => translation.isOwnVoiceTranslated).thenReturn(ownVoice);
    when(() => translation.close()).thenAnswer((_) async {});

    final audio = _MockAudioSession();
    when(() => audio.deactivate()).thenAnswer((_) async {});
    final route = _MockAudioRoute();
    when(() => route.stop()).thenAnswer((_) async {});

    restored = null;
    await getIt.reset();
    getIt
      ..registerSingleton<CallCubit>(calls)
      ..registerSingleton<CallAudioSessionService>(audio)
      ..registerSingleton<AudioRouteService>(route);
    registerMinutesShop();
  });

  tearDown(() async {
    await MinimizedCallController.instance.dismiss(disconnect: false);
    await getIt.reset();
    await callStates.close();
    await events.close();
  });

  Future<void> minimize(WidgetTester tester, {String? groupRoomId}) async {
    Widget remember(BuildContext _, GoRouterState state) {
      restored = state.extra as Map<String, dynamic>;
      return const Scaffold(body: Text('call screen'));
    }

    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: GoRouter(
          navigatorKey: globalNavigatorKey,
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => const Scaffold(body: Text('chats')),
            ),
            GoRoute(path: AppRouterName.videoCall, builder: remember),
            GoRoute(path: '/group_call/:id', builder: remember),
          ],
        ),
      ),
    );
    MinimizedCallController.instance.minimize(
      room: room,
      contactName: 'Omar',
      isVideo: true,
      livekitUrl: 'wss://call.test',
      livekitToken: 'token',
      startedAt: DateTime(2026),
      translation: translation,
      roomName: 'room-1',
      groupRoomId: groupRoomId,
    );
    await tester.pumpAndSettle();
    expect(find.byType(MinimizedCallWindow), findsOneWidget);
  }

  testWidgets('a 1:1 call comes back with its translation and room name', (
    tester,
  ) async {
    await minimize(tester);
    await tester.tap(find.text('Omar'));
    await tester.pumpAndSettle();

    expect(find.byType(MinimizedCallWindow), findsNothing);
    expect(restored?['translationCubit'], same(translation));
    expect(restored?['roomName'], 'room-1');
    expect(restored?['externalRoom'], same(room));
    verifyNever(() => translation.close());
  });

  testWidgets('a group call comes back with its translation', (tester) async {
    await minimize(tester, groupRoomId: 'group-1');
    await tester.tap(find.text('Omar'));
    await tester.pumpAndSettle();

    expect(restored?['translationCubit'], same(translation));
    verifyNever(() => translation.close());
  });

  testWidgets('says why translation stopped while the call is minimized', (
    tester,
  ) async {
    await minimize(tester);
    events.add(TranslationCreditsExhausted());
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('tells the user that somebody translates their voice', (
    tester,
  ) async {
    await minimize(tester);
    ownVoice.value = true;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('translation_consent.own_voice'), findsOneWidget);
  });

  testWidgets('a call that ends while minimized ends its translation', (
    tester,
  ) async {
    await minimize(tester);
    callStates.add(CallEnded());
    await tester.pumpAndSettle();

    expect(find.byType(MinimizedCallWindow), findsNothing);
    verify(() => translation.close()).called(1);
    verify(() => room.disconnect()).called(1);
  });
}
