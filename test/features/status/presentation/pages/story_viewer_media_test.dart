import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/utils/auth_token_cache.dart';
import 'package:ciro_chat_app/features/status/domain/entities/status_content_type.dart';
import 'package:ciro_chat_app/features/status/domain/entities/status_entity.dart';
import 'package:ciro_chat_app/features/status/presentation/bloc/status_cubit.dart';
import 'package:ciro_chat_app/features/status/presentation/pages/story_viewer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:mocktail/mocktail.dart';
import 'package:video_player/video_player.dart' show VideoPlayer;
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import '../../../family_allowance/presentation/ui_test_helpers.dart';

class _MockStatusCubit extends MockCubit<StatusState> implements StatusCubit {}

const _videoLength = Duration(seconds: 12);
const _voiceLength = Duration(seconds: 1);

/// A phone player that plays by the clock of the test.
class _FakeVideos extends VideoPlayerPlatform {
  final sources = <DataSource>[];
  final log = <String>[];
  bool fails = false;
  bool answers = true;
  final _events = <int, StreamController<VideoEvent>>{};
  Duration position = Duration.zero;
  Timer? _clock;

  @override
  Future<void> init() async {}

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    sources.add(options.dataSource);
    position = Duration.zero;
    return sources.length;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) {
    final events = StreamController<VideoEvent>();
    _events[playerId] = events;
    if (fails) {
      events.addError(PlatformException(code: 'x', message: 'no video'));
    } else if (answers) {
      events.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          duration: _videoLength,
          size: const Size(90, 160),
        ),
      );
    }
    return events.stream;
  }

  @override
  Future<void> play(int playerId) async {
    log.add('play $playerId');
    _clock?.cancel();
    _clock = Timer.periodic(const Duration(milliseconds: 100), (_) {
      position += const Duration(milliseconds: 100);
      if (position < _videoLength) return;
      _clock?.cancel();
      _events[playerId]!.add(VideoEvent(eventType: VideoEventType.completed));
    });
  }

  @override
  Future<void> pause(int playerId) async {
    log.add('pause $playerId');
    _clock?.cancel();
  }

  @override
  Future<void> dispose(int playerId) async {
    log.add('dispose $playerId');
    _clock?.cancel();
  }

  @override
  Future<Duration> getPosition(int playerId) async => position;

  @override
  Future<void> seekTo(int playerId, Duration to) async => position = to;

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const SizedBox.expand();
}

class _FakeAudio extends JustAudioPlatform {
  final players = <_FakeAudioPlayer>[];
  bool fails = false;

  @override
  Future<AudioPlayerPlatform> init(InitRequest request) async {
    final player = _FakeAudioPlayer(request.id, fails: fails);
    players.add(player);
    return player;
  }

  @override
  Future<DisposePlayerResponse> disposePlayer(
    DisposePlayerRequest request,
  ) async {
    players.firstWhere((p) => p.id == request.id).stop();
    return DisposePlayerResponse();
  }
}

class _FakeAudioPlayer extends AudioPlayerPlatform {
  _FakeAudioPlayer(super.id, {required this.fails});

  final bool fails;
  final _events = StreamController<PlaybackEventMessage>.broadcast();
  UriAudioSourceMessage? source;
  Timer? _end;
  Completer<PlayResponse>? _playing;
  bool isPlaying = false;

  void _emit(ProcessingStateMessage state, {Duration at = Duration.zero}) =>
      _events.add(
        PlaybackEventMessage(
          processingState: state,
          updateTime: DateTime.now(),
          updatePosition: at,
          bufferedPosition: at,
          duration: _voiceLength,
          icyMetadata: null,
          currentIndex: 0,
          androidAudioSessionId: null,
        ),
      );

  void stop() {
    _end?.cancel();
    isPlaying = false;
    if (_playing?.isCompleted == false) _playing!.complete(PlayResponse());
  }

  @override
  Stream<PlaybackEventMessage> get playbackEventMessageStream => _events.stream;

  @override
  Future<LoadResponse> load(LoadRequest request) async {
    final list = request.audioSourceMessage as ConcatenatingAudioSourceMessage;
    source = list.children.single as UriAudioSourceMessage;
    if (fails) throw PlatformException(code: '1', message: 'no sound');
    _emit(ProcessingStateMessage.ready);
    return LoadResponse(duration: _voiceLength);
  }

  @override
  Future<PlayResponse> play(PlayRequest request) {
    isPlaying = true;
    _playing = Completer();
    _end = Timer(_voiceLength, () {
      _emit(ProcessingStateMessage.completed, at: _voiceLength);
      stop();
    });
    return _playing!.future;
  }

  @override
  Future<PauseResponse> pause(PauseRequest request) async {
    stop();
    return PauseResponse();
  }

  @override
  Future<SeekResponse> seek(SeekRequest request) async => SeekResponse();

  @override
  Future<SetVolumeResponse> setVolume(SetVolumeRequest request) async =>
      SetVolumeResponse();

  @override
  Future<SetSpeedResponse> setSpeed(SetSpeedRequest request) async =>
      SetSpeedResponse();

  @override
  Future<SetPitchResponse> setPitch(SetPitchRequest request) async =>
      SetPitchResponse();

  @override
  Future<SetSkipSilenceResponse> setSkipSilence(
    SetSkipSilenceRequest request,
  ) async => SetSkipSilenceResponse();

  @override
  Future<SetLoopModeResponse> setLoopMode(SetLoopModeRequest request) async =>
      SetLoopModeResponse();

  @override
  Future<SetShuffleModeResponse> setShuffleMode(
    SetShuffleModeRequest request,
  ) async => SetShuffleModeResponse();

  @override
  Future<SetShuffleOrderResponse> setShuffleOrder(
    SetShuffleOrderRequest request,
  ) async => SetShuffleOrderResponse();

  @override
  Future<SetAndroidAudioAttributesResponse> setAndroidAudioAttributes(
    SetAndroidAudioAttributesRequest request,
  ) async => SetAndroidAudioAttributesResponse();

  @override
  Future<DisposeResponse> dispose(DisposeRequest request) async {
    stop();
    return DisposeResponse();
  }
}

StatusEntity _status(
  String id,
  StatusContentType type, {
  String? url,
  String? text,
}) => StatusEntity(
  id: id,
  authorId: 'anna',
  authorName: 'Anna',
  authorAvatar: '',
  timestamp: DateTime(2026, 7, 28, 10),
  expiresAt: DateTime(2026, 7, 29, 10),
  contentType: type,
  mediaUrl: url,
  textContent: text,
);

final _video = _status(
  'v',
  StatusContentType.video,
  url: '/status/media/v/a.mp4',
);
final _voice = _status(
  'a',
  StatusContentType.voice,
  url: '/status/media/a/b.m4a',
);
final _text = _status('t', StatusContentType.text, text: 'hello');

void main() {
  late _FakeVideos videos;
  late _FakeAudio audio;
  late _MockStatusCubit cubit;

  setUpAll(() async {
    await initUiTests();
    dotenv.loadFromString(envString: 'API_URL=https://api.example.com');
  });

  setUp(() {
    VideoPlayerPlatform.instance = videos = _FakeVideos();
    JustAudioPlatform.instance = audio = _FakeAudio();
    cubit = stub<_MockStatusCubit, StatusState>(
      _MockStatusCubit(),
      StatusInitial(),
    );
    when(() => cubit.markStatusAsViewed(any())).thenAnswer((_) async {});
    AuthTokenCache.set('token');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('com.ryanheise.audio_session'),
          (_) async => null,
        );
  });

  tearDown(() => AuthTokenCache.set(null));

  /// Lets [time] pass in small steps, as the players report often. Closing a
  /// stream ends outside the clock of the test, which `runAsync` allows.
  Future<void> waitInSteps(WidgetTester tester, Duration time) async {
    const step = Duration(milliseconds: 100);
    for (var t = Duration.zero; t < time; t += step) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(step);
    }
  }

  /// The page under the viewer, with a button that opens it.
  Future<void> pumpPage(
    WidgetTester tester,
    List<StatusEntity> statuses, {
    Locale locale = const Locale('en'),
  }) async {
    await pumpUi(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => BlocProvider<StatusCubit>.value(
                value: cubit,
                child: StoryViewerScreen(statuses: statuses),
              ),
            ),
          ),
          child: const Text('open'),
        ),
      ),
      locale: locale,
      scaffold: true,
    );
  }

  Future<void> openViewer(
    WidgetTester tester,
    List<StatusEntity> statuses, {
    Locale locale = const Locale('en'),
  }) async {
    await pumpPage(tester, statuses, locale: locale);
    await tester.tap(find.text('open'));
    await tester.pump();
    // The page slides in, then the player loads.
    await waitInSteps(tester, const Duration(milliseconds: 600));
  }

  double progress(WidgetTester tester, {int segment = 0}) => tester
      .widgetList<FractionallySizedBox>(find.byType(FractionallySizedBox))
      .elementAt(segment)
      .widthFactor!;

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  Finder failure([Locale locale = const Locale('en')]) =>
      find.text(tr(locale, 'status_create.play_failed'));

  testWidgets('a video plays with the login, the bar follows its length', (
    tester,
  ) async {
    await openViewer(tester, [_video, _text]);
    final source = videos.sources.single;
    expect(source.uri, 'https://api.example.com/status/media/v/a.mp4');
    expect(source.httpHeaders, {'Authorization': 'Bearer token'});
    expect(find.byType(VideoPlayer), findsOneWidget);

    // Six of twelve seconds: a picture would be over by now.
    await waitInSteps(tester, const Duration(seconds: 6) - videos.position);
    expect(progress(tester), closeTo(0.5, 0.05));
    expect(find.text('hello'), findsNothing);

    await waitInSteps(tester, const Duration(milliseconds: 6500));
    expect(find.text('hello'), findsOneWidget);
    expect(videos.log, contains('dispose 1'));
    await close(tester);
  });

  testWidgets('holding the screen pauses the video, letting go plays it', (
    tester,
  ) async {
    await openViewer(tester, [_video, _text]);
    final finger = await tester.startGesture(const Offset(300, 700));
    await tester.pump(const Duration(milliseconds: 600));
    expect(videos.log.last, 'pause 1');
    final held = progress(tester);
    await waitInSteps(tester, const Duration(seconds: 20));
    expect(progress(tester), held);

    await finger.up();
    await waitInSteps(tester, const Duration(seconds: 1));
    expect(videos.log.last, 'play 1');
    expect(progress(tester), greaterThan(held));
    await close(tester);
  });

  testWidgets('the app in the background and a page on top pause it', (
    tester,
  ) async {
    await openViewer(tester, [_video]);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(videos.log.last, 'pause 1');
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(videos.log.last, 'play 1');

    final navigator = Navigator.of(
      tester.element(find.byType(StoryViewerScreen)),
    );
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const Text('on top')),
      ),
    );
    await waitInSteps(tester, const Duration(seconds: 1));
    expect(videos.log.last, 'pause 1');
    navigator.pop();
    await waitInSteps(tester, const Duration(seconds: 1));
    expect(videos.log.last, 'play 1');
    await close(tester);
  });

  testWidgets('closing the viewer stops the player', (tester) async {
    await openViewer(tester, [_video]);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await waitInSteps(tester, const Duration(seconds: 1));
    expect(find.byType(StoryViewerScreen), findsNothing);
    expect(videos.log, contains('dispose 1'));
  });

  for (final locale in kLocales) {
    testWidgets('a video that fails says so, then the next one ($locale)', (
      tester,
    ) async {
      videos.fails = true;
      await openViewer(tester, [_video, _text], locale: locale);
      expect(failure(locale), findsOneWidget);
      expect(tester.takeException(), isNull);
      await waitInSteps(tester, const Duration(seconds: 6));
      expect(find.text('hello'), findsOneWidget);
      await close(tester);
    });
  }

  testWidgets('a video that never loads does not block the next one', (
    tester,
  ) async {
    videos.answers = false;
    await openViewer(tester, [_video, _text]);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await waitInSteps(tester, const Duration(seconds: 20));
    expect(failure(), findsOneWidget);
    await waitInSteps(tester, const Duration(seconds: 6));
    expect(find.text('hello'), findsOneWidget);
    await close(tester);
  });

  Future<void> waitForReal(WidgetTester tester, Duration time) async {
    const step = Duration(milliseconds: 50);
    for (var t = Duration.zero; t < time; t += step) {
      await Future<void>.delayed(step);
      await tester.pump(step);
    }
  }

  /// just_audio cannot be closed under the clock of the test, so these two run
  /// in real time.
  void voiceTest(
    String name,
    Future<void> Function(WidgetTester) body, {
    bool fails = false,
  }) => testWidgets(name, (tester) async {
    audio.fails = fails;
    await pumpPage(tester, [_voice, _text]);
    await tester.runAsync(() async {
      await tester.tap(find.text('open'));
      await tester.pump();
      await waitForReal(tester, const Duration(milliseconds: 600));
      await body(tester);
      await close(tester);
      await waitForReal(tester, const Duration(milliseconds: 200));
    });
  });

  voiceTest('a voice recording plays with the login, then the next one', (
    tester,
  ) async {
    final player = audio.players.last;
    expect(player.source!.uri, 'https://api.example.com/status/media/a/b.m4a');
    expect(player.source!.headers, {'Authorization': 'Bearer token'});
    expect(player.isPlaying, isTrue);
    expect(find.byIcon(Icons.mic), findsOneWidget);
    expect(find.text('hello'), findsNothing);

    // A picture would still be there.
    await waitForReal(tester, const Duration(milliseconds: 1500));
    expect(find.text('hello'), findsOneWidget);
    expect(player.isPlaying, isFalse);
  });

  voiceTest('a voice recording that fails says so', fails: true, (
    tester,
  ) async {
    expect(failure(), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await waitForReal(tester, const Duration(milliseconds: 200));
    expect(find.text('hello'), findsOneWidget);
  });

  testWidgets('a text still stays for five seconds', (tester) async {
    await openViewer(tester, [_text, _video]);
    await waitInSteps(tester, const Duration(seconds: 3));
    expect(find.text('hello'), findsOneWidget);
    await waitInSteps(tester, const Duration(milliseconds: 2500));
    expect(videos.sources, hasLength(1));
    await close(tester);
  });
}
