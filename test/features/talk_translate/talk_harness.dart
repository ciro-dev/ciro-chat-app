import 'dart:async';
import 'dart:typed_data';

import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/talk_translate/domain/entities/talk_event.dart';
import 'package:ciro_chat_app/features/talk_translate/domain/entities/talk_side.dart';
import 'package:ciro_chat_app/features/talk_translate/domain/repositories/talk_translate_repository.dart';
import 'package:ciro_chat_app/features/talk_translate/domain/services/talk_audio.dart';
import 'package:ciro_chat_app/features/talk_translate/presentation/bloc/talk_translate_cubit.dart';
import 'package:ciro_chat_app/features/translation/domain/repositories/translation_repository.dart';
import 'package:ciro_chat_app/features/video_call/presentation/bloc/call_cubit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

import '../translation/consent_stub.dart';

/// Keeps what the app sends and plays the server's part.
class FakeTalkRepository implements TalkTranslateRepository {
  final _events = StreamController<TalkEvent>.broadcast(sync: true);
  final connected = ValueNotifier(true);
  final sent = <String>[];
  final chunks = <Uint8List>[];
  final sequence = <int>[];
  String? requestId;
  String? otherLanguage;

  void reply(TalkEvent Function(String id) event) =>
      _events.add(event(requestId!));

  @override
  Stream<TalkEvent> get events => _events.stream;

  @override
  ValueListenable<bool> get isConnected => connected;

  @override
  void start({
    required String requestId,
    required String sourceLanguage,
    required String targetLanguage,
  }) {
    this.requestId = requestId;
    sent.add('start $sourceLanguage>$targetLanguage');
  }

  @override
  void sendAudio({
    required String requestId,
    required int seq,
    required Uint8List pcm,
  }) {
    chunks.add(pcm);
    sequence.add(seq);
  }

  @override
  void stop(String requestId) => sent.add('stop');

  @override
  void cancel(String requestId) => sent.add('cancel');

  @override
  Future<String?> lastOtherLanguage() async => otherLanguage;

  @override
  Future<void> saveOtherLanguage(String language) async =>
      otherLanguage = language;
}

class FakeTalkRecorder implements TalkRecorder {
  FakeTalkRecorder(this.log);

  final List<String> log;
  final interrupted = StreamController<void>.broadcast(sync: true);
  StreamController<Uint8List>? _sound;
  bool allowed = true;
  bool grants = true;
  Object? failure;

  /// Holds [start] back, as a slow phone does.
  Completer<void>? slow;
  bool get isRecording => _sound != null;

  void speak(int bytes) => speakBytes(Uint8List(bytes));

  void speakBytes(Uint8List bytes) => _sound!.add(bytes);

  @override
  Future<bool> isAllowed() async => allowed;

  @override
  Future<bool> askPermission() async {
    log.add('ask');
    return allowed = grants;
  }

  @override
  Future<Stream<Uint8List>> start() async {
    log.add('record');
    await slow?.future;
    if (failure != null) throw failure!;
    return (_sound = StreamController<Uint8List>.broadcast(sync: true)).stream;
  }

  @override
  Future<void> stop() async {
    if (_sound == null) return;
    log.add('record off');
    await _sound?.close();
    _sound = null;
  }

  @override
  Stream<void> get interruptions => interrupted.stream;

  @override
  Future<void> dispose() async => log.add('recorder gone');
}

class FakeTalkPlayer implements TalkPlayer {
  FakeTalkPlayer(this.log);

  final List<String> log;

  /// The bytes heard, one list for every [play].
  final heard = <List<int>>[];
  Completer<void>? _playing;

  /// The speaker reaches the end of what it was given.
  void finish() {
    if (_playing?.isCompleted == false) _playing!.complete();
  }

  @override
  Future<void> play(Stream<Uint8List> audio) {
    log.add('play');
    final bytes = <int>[];
    heard.add(bytes);
    audio.listen(bytes.addAll);
    return (_playing = Completer<void>()).future;
  }

  @override
  Future<void> stop() async {
    if (_playing?.isCompleted == false) log.add('play off');
    finish();
  }

  @override
  Future<void> dispose() async => log.add('player gone');
}

class _MockTranslationRepository extends Mock
    implements TranslationRepository {}

class MockCallCubit extends MockCubit<CallState> implements CallCubit {}

const kActiveCall = CallActive(
  livekitToken: 't',
  livekitUrl: 'u',
  contactName: 'Sara',
  isVideo: false,
  chatRoomId: 'r',
);

/// A [TalkTranslateCubit] with a fake server, microphone and speaker.
class TalkHarness {
  TalkHarness({
    int balance = 3600,
    CallState call = const CallIdle(),
    bool consent = true,
  }) : _balance = balance,
       consent = FakeConsent(given: consent) {
    whenListen(calls, _calls.stream, initialState: call);
    when(translation.remainingSeconds).thenAnswer((_) async {
      balanceReads++;
      return right(_balance);
    });
    cubit = TalkTranslateCubit(
      repository,
      recorder,
      player,
      translation,
      calls,
      this.consent,
    );
    cubit.notices.listen(notices.add);
  }

  /// What the microphone and the speaker did, in order.
  final log = <String>[];
  final repository = FakeTalkRepository();
  late final recorder = FakeTalkRecorder(log);
  late final player = FakeTalkPlayer(log);
  final translation = _MockTranslationRepository();
  final calls = MockCallCubit();
  final FakeConsent consent;
  final _calls = StreamController<CallState>.broadcast(sync: true);
  final notices = <TalkNotice>[];
  int _balance;
  int balanceReads = 0;
  late final TalkTranslateCubit cubit;

  TalkTranslateState get state => cubit.state;

  set balance(int seconds) => _balance = seconds;

  void call(CallState state) => _calls.add(state);

  /// Lets everything that waits for a future go on.
  Future<void> settle() => pumpEventQueue();

  Future<void> speak(
    TalkSide side, {
    int bytes = 5 * 3200,
    String? region,
  }) async {
    unawaited(cubit.press(side, region: region));
    await settle();
    recorder.speak(bytes);
  }

  Future<void> letGo(TalkSide side) async {
    unawaited(cubit.release(side));
    await settle();
  }

  /// The whole answer to one press.
  void answer(String source, String translation, {int left = 3000}) {
    repository
      ..reply((id) => TalkReady(id, remainingSeconds: 3600))
      ..reply((id) => TalkText(id, source, isTranslation: false, isFinal: true))
      ..reply(
        (id) => TalkText(id, translation, isTranslation: true, isFinal: true),
      )
      ..reply((id) => TalkAudio(id, Uint8List.fromList([1, 2])))
      ..reply((id) => TalkAudio(id, Uint8List.fromList([3, 4])))
      ..reply((id) => TalkDone(id, remainingSeconds: left));
  }
}
