import 'dart:async';
import 'dart:collection';

import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/core/routing/app_router.dart';
import 'package:ciro_chat_app/core/services/audio_route_service.dart';
import 'package:ciro_chat_app/core/services/call_audio_session_service.dart';
import 'package:ciro_chat_app/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:ciro_chat_app/features/chat/data/datasources/chat_local_data_source.dart';
import 'package:ciro_chat_app/features/translation/domain/entities/translation_subscription.dart';
import 'package:ciro_chat_app/features/translation/domain/repositories/translation_repository.dart';
import 'package:ciro_chat_app/features/translation/presentation/bloc/translation_cubit.dart';
import 'package:ciro_chat_app/features/video_call/domain/repositories/video_call_repository.dart';
import 'package:ciro_chat_app/features/video_call/presentation/bloc/call_cubit.dart';
import 'package:ciro_chat_app/features/video_call/presentation/pages/group_call_screen.dart';
import 'package:ciro_chat_app/features/video_call/presentation/pages/video_call_screen.dart';
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart' show Right, unit;
import 'package:go_router/go_router.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:mocktail/mocktail.dart';

import '../../family_allowance/presentation/ui_test_helpers.dart';
import '../../payment/minutes_shop_stub.dart';
import '../../translation/consent_stub.dart';

class MockRoom extends Mock implements Room {}

class MockRemoteParticipant extends Mock implements RemoteParticipant {}

class MockCallCubit extends MockCubit<CallState> implements CallCubit {}

class MockTranslationRepository extends Mock implements TranslationRepository {}

class _MockAuthCubit extends MockCubit<AuthState> implements AuthCubit {}

class _MockVideoCallRepository extends Mock implements VideoCallRepository {}

class _MockAudioSession extends Mock implements CallAudioSessionService {}

class _MockChats extends Mock implements ChatLocalDataSource {}

class _MockAudioRoute extends Mock implements AudioRouteService {}

/// The real 1:1 call screen in a room whose people the test decides.
class CallScreenHarness {
  final room = MockRoom();
  final calls = MockCallCubit();
  final callStates = StreamController<CallState>.broadcast();
  final translationRepository = MockTranslationRepository();
  final roomEvents = EventsEmitter<RoomEvent>();
  final _people = <String, RemoteParticipant>{};
  final _roomListeners = <VoidCallback>[];
  late final translation = TranslationCubit(translationRepository, consent);
  final consent = FakeConsent();

  /// The calls in which somebody translates the voice of this user.
  final translatedRooms = ValueNotifier<Set<String>>(const {});

  // The server's side of the translation.
  late void Function(String, String, int) onSubscribed;
  late void Function(String, String) onDenied;
  late void Function(String, String, bool) onUnavailable;
  late void Function(String) onCreditsExhausted;

  static void registerFallbacks() {
    registerFallbackValue(TranslationMode.captions);
    registerFallbackValue(MockRoom());
    registerFallbackValue(() {});
  }

  MockRemoteParticipant join(String identity) {
    final p = MockRemoteParticipant();
    when(() => p.identity).thenReturn(identity);
    when(() => p.name).thenReturn(identity);
    when(() => p.videoTrackPublications).thenReturn([]);
    when(() => p.audioTrackPublications).thenReturn([]);
    when(() => p.isSpeaking).thenReturn(false);
    when(() => p.isMicrophoneEnabled()).thenReturn(true);
    when(() => p.isCameraEnabled()).thenReturn(false);
    _people[identity] = p;
    return p;
  }

  void leave(String identity) => _people.remove(identity);

  /// What LiveKit does after anything in the room changed.
  void notify() {
    for (final listener in [..._roomListeners]) {
      listener();
    }
  }

  Future<void> setUp() async {
    when(
      () => room.remoteParticipants,
    ).thenAnswer((_) => UnmodifiableMapView(_people));
    when(() => room.connectionState).thenReturn(ConnectionState.connected);
    when(
      () => room.createListener(),
    ).thenAnswer((_) => EventsListener<RoomEvent>(roomEvents));
    when(() => room.addListener(any())).thenAnswer(
      (i) => _roomListeners.add(i.positionalArguments.first as VoidCallback),
    );
    when(
      () => room.removeListener(any()),
    ).thenAnswer((i) => _roomListeners.remove(i.positionalArguments.first));
    when(() => room.disconnect()).thenAnswer((_) async {});

    whenListen(
      calls,
      callStates.stream,
      initialState: const CallActive(
        livekitToken: 'token',
        livekitUrl: 'wss://call.test',
        contactName: 'Omar',
        chatRoomId: 'call_me_omar',
      ),
    );
    when(() => calls.sideEvents).thenAnswer((_) => const Stream.empty());

    final t = translationRepository;
    when(() => t.attachRoom(any())).thenAnswer((_) => const Stream.empty());
    when(
      () => t.subscribe(
        roomId: any(named: 'roomId'),
        speakerId: any(named: 'speakerId'),
        targetLanguage: any(named: 'targetLanguage'),
        mode: any(named: 'mode'),
      ),
    ).thenReturn(const Right(unit));
    when(
      () => t.unsubscribe(
        roomId: any(named: 'roomId'),
        speakerId: any(named: 'speakerId'),
      ),
    ).thenReturn(const Right(unit));
    when(() => t.translatedRooms).thenReturn(translatedRooms);
    when(t.remainingSeconds).thenAnswer((_) async => const Right(600));
    when(() => t.onSubscribed = any()).thenAnswer((i) {
      onSubscribed = i.positionalArguments.first as dynamic;
      return null;
    });
    when(() => t.onDenied = any()).thenAnswer((i) {
      onDenied = i.positionalArguments.first as dynamic;
      return null;
    });
    when(() => t.onUnavailable = any()).thenAnswer((i) {
      onUnavailable = i.positionalArguments.first as dynamic;
      return null;
    });
    when(() => t.onCreditsExhausted = any()).thenAnswer((i) {
      onCreditsExhausted = i.positionalArguments.first as dynamic;
      return null;
    });

    final auth = _MockAuthCubit();
    when(() => auth.state).thenReturn(AuthInitial());
    final calling = _MockVideoCallRepository();
    when(() => calling.setCallServiceActive(any())).thenAnswer((_) async {});
    final session = _MockAudioSession();
    when(() => session.deactivate()).thenAnswer((_) async {});
    final route = _MockAudioRoute();
    when(() => route.routeStream).thenAnswer((_) => const Stream.empty());
    when(() => route.start()).thenAnswer((_) async {});
    when(() => route.stop()).thenAnswer((_) async {});
    when(
      () => route.applyDefaultForCall(isVideo: any(named: 'isVideo')),
    ).thenAnswer((_) async {});

    final chats = _MockChats();
    when(() => chats.getRoomById(any())).thenAnswer((_) async => null);

    await getIt.reset();
    getIt
      ..registerSingleton<AuthCubit>(auth)
      ..registerSingleton<ChatLocalDataSource>(chats)
      ..registerSingleton<CallCubit>(calls)
      ..registerSingleton<VideoCallRepository>(calling)
      ..registerSingleton<CallAudioSessionService>(session)
      ..registerSingleton<AudioRouteService>(route);
    registerMinutesShop();
    registerConsent(consent);
  }

  Future<void> tearDown() async {
    if (!translation.isClosed) await translation.close();
    await callStates.close();
    await getIt.reset();
  }

  /// Opens the 1:1 call, or the [group] call, over a page that says "chats".
  Future<void> open(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double textScale = 1,
    bool group = false,
  }) async {
    if (group) {
      when(() => calls.state).thenReturn(
        const CallActive(
          livekitToken: 'token',
          livekitUrl: 'wss://call.test',
          contactName: 'Family',
          chatRoomId: 'group-1',
        ),
      );
    }
    await pumpUi(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => context.push(AppRouterName.videoCall),
          child: const Text('chats'),
        ),
      ),
      scaffold: true,
      locale: locale,
      textScale: textScale,
      width: 390,
      height: 844,
      extraRoutes: {
        AppRouterName.videoCall: (_) => ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, _) => BlocProvider<CallCubit>.value(
            value: calls,
            child: group
                ? GroupCallScreen(
                    roomId: 'group-1',
                    externalRoom: room,
                    translationCubit: translation,
                  )
                : VideoCallScreen(
                    contactName: 'Omar',
                    livekitUrl: 'wss://call.test',
                    livekitToken: 'token',
                    roomName: 'call_me_omar',
                    externalRoom: room,
                    translationCubit: translation,
                  ),
          ),
        ),
      },
    );
    await tester.tap(find.text('chats'));
    await settle(tester);
  }

  /// The call screen has a running clock, so it never settles by itself.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
}
