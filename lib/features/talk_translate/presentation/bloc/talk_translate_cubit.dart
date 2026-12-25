import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import 'package:uuid/uuid.dart';

import '../../../translation/data/services/translation_consent.dart';
import '../../../translation/domain/repositories/translation_repository.dart';
import '../../../video_call/presentation/bloc/call_cubit.dart';
import '../../domain/entities/talk_event.dart';
import '../../domain/entities/talk_side.dart';
import '../../domain/repositories/talk_translate_repository.dart';
import '../../domain/services/pcm_chunker.dart';
import '../../domain/services/talk_audio.dart';
import 'talk_translate_state.dart';

export 'talk_translate_state.dart';

/// One press of a button, until all of its translation has arrived.
class _Request {
  _Request(this.turn);

  /// The bubble of this press. It is on screen once there is a text for it.
  TalkTurn turn;
  final String id = const Uuid().v4();
  final chunker = PcmChunker(TalkTranslateCubit.chunkBytes);

  /// The translation's voice. It waits in here until someone listens, and
  /// that is after the button is let go.
  final voice = StreamController<Uint8List>();

  /// The texts that will not change any more.
  final finals = {false: '', true: ''};

  /// Completes when the microphone is on, or will not be for this press.
  final microphone = Completer<void>();
  int sent = 0;
  bool started = false;
  bool letGo = false;

  /// [voice] is being played.
  bool heard = false;
}

/// Two people and one phone: each holds their own button and speaks, and the
/// other reads and hears it in their language.
@injectable
class TalkTranslateCubit extends Cubit<TalkTranslateState> {
  TalkTranslateCubit(
    this._repository,
    this._recorder,
    this._player,
    this._translation,
    this._calls,
    this._consent,
  ) : super(TalkTranslateState(inCall: _isBusy(_calls.state))) {
    _subscriptions = [
      _repository.events.listen(_onEvent),
      _recorder.interruptions.listen((_) => interrupt()),
      _calls.stream.listen(_onCall),
    ];
    _repository.isConnected.addListener(_onConnection);
    _consent.given.addListener(_onConsent);
  }

  /// 100 ms of the microphone.
  static const chunkBytes = 3200;

  /// A shorter press has no word in it.
  static const _shortestPress = 3;

  /// How long the server may stay silent after the button is let go.
  @visibleForTesting
  static const patience = Duration(seconds: 20);

  final TalkTranslateRepository _repository;
  final TalkRecorder _recorder;
  final TalkPlayer _player;
  final TranslationRepository _translation;
  final CallCubit _calls;
  final TranslationConsent _consent;

  late final List<StreamSubscription<void>> _subscriptions;
  final _notices = StreamController<TalkNotice>.broadcast();

  /// The voice of every turn, to hear it again. Gone when the screen closes.
  final _voices = <int, List<Uint8List>>{};
  _Request? _request;
  Timer? _silence;
  int _turnIds = 0;
  int _plays = 0;

  Stream<TalkNotice> get notices => _notices.stream;

  /// Starts with [appLanguage] every time the screen opens.
  Future<void> open(String appLanguage) async {
    final mine = myTalkLanguage(appLanguage);
    emit(
      state.copyWith(
        myLanguage: mine,
        otherLanguage: otherTalkLanguage(mine: mine),
      ),
    );
    unawaited(loadBalance());
    unawaited(_consent.load());
    final last = await _repository.lastOtherLanguage();
    if (isClosed || state.myLanguage != mine) return;
    emit(
      state.copyWith(
        otherLanguage: otherTalkLanguage(mine: mine, last: last),
      ),
    );
  }

  Future<void> loadBalance() async {
    final result = await _translation.remainingSeconds();
    if (isClosed) return;
    result.fold(
      (_) {},
      (seconds) => emit(state.copyWith(remainingSeconds: seconds)),
    );
  }

  void pickLanguage(TalkSide side, String language) {
    if (language == state.languageOf(side)) return;
    // The two sides swap when they would end up with the same language.
    final opposite = language == state.languageOf(side.opposite)
        ? state.languageOf(side)
        : state.languageOf(side.opposite);
    final (mine, other) = side == TalkSide.me
        ? (language, opposite)
        : (opposite, language);
    if (other != state.otherLanguage) {
      unawaited(_repository.saveOtherLanguage(other));
    }
    emit(state.copyWith(myLanguage: mine, otherLanguage: other));
  }

  /// [side] holds their button. [region] is the phone's country.
  Future<void> press(TalkSide side, {String? region}) async {
    if (!state.canSpeak) return;
    if (!_consent.given.value) return _notices.add(TalkNotice.consentNeeded);
    if (!_repository.isConnected.value) return _notices.add(TalkNotice.offline);
    if (state.remainingSeconds == 0) {
      return _notices.add(TalkNotice.outOfMinutes);
    }
    final request = _request = _Request(
      TalkTurn(
        id: _turnIds++,
        side: side,
        sourceLanguage: state.languageOf(side),
        targetLanguage: state.languageOf(side.opposite),
      ),
    );
    emit(
      state.copyWith(
        holding: () => side,
        levels: const [],
        recorded: Duration.zero,
      ),
    );
    try {
      // The microphone must not record what the phone is saying.
      await _stopPlaying();
      if (!await _recorder.isAllowed()) {
        // The system asks over this screen, so the finger is not on the
        // button any more when the answer comes.
        _end(request);
        if (!await _recorder.askPermission() && !isClosed) {
          _notices.add(TalkNotice.microphoneRefused);
        }
        return;
      }
      if (!_isCurrent(request) || request.letGo) return;
      request.started = true;
      _repository.start(
        requestId: request.id,
        sourceLanguage: speechLanguage(
          request.turn.sourceLanguage,
          region: region,
        ),
        targetLanguage: request.turn.targetLanguage,
      );
      final sound = await _recorder.start();
      sound.listen((bytes) => _onSound(request, bytes));
      if (!_isCurrent(request)) await _recorder.stop();
    } catch (e) {
      debugPrint('[TalkTranslate] Could not record: $e');
      _fail(request, TalkNotice.tryAgain);
    } finally {
      request.microphone.complete();
    }
  }

  void _onSound(_Request request, Uint8List bytes) {
    if (!_isCurrent(request)) return;
    for (final chunk in request.chunker.add(bytes)) {
      _send(request, chunk);
    }
  }

  void _send(_Request request, Uint8List chunk) {
    _repository.sendAudio(
      requestId: request.id,
      seq: request.sent++,
      pcm: chunk,
    );
    if (state.holding == null) return;
    final levels = [...state.levels, loudness(chunk)];
    emit(
      state.copyWith(
        levels: levels.length > TalkTranslateState.levelCount
            ? levels.sublist(1)
            : levels,
        recorded: Duration(milliseconds: request.sent * 100),
      ),
    );
  }

  /// [side] lets their button go.
  Future<void> release(TalkSide side) async {
    final request = _request;
    if (request == null || request.letGo || state.holding != side) return;
    request.letGo = true;
    emit(state.copyWith(holding: () => null, translating: true));
    await request.microphone.future;
    await _stopRecording();
    if (!_isCurrent(request)) return;
    final last = request.chunker.flush();
    if (last != null) _send(request, last);
    if (request.sent < _shortestPress) {
      return _fail(request, TalkNotice.holdLonger);
    }
    _repository.stop(request.id);
    _waitForServer(request);
    unawaited(_hear(request));
  }

  void _waitForServer(_Request request) {
    _silence?.cancel();
    _silence = Timer(patience, () => _fail(request, TalkNotice.serviceOutage));
  }

  void _onEvent(TalkEvent event) {
    final request = _request;
    if (request == null || event.requestId != request.id) return;
    if (request.letGo) _waitForServer(request);
    switch (event) {
      case TalkReady(:final remainingSeconds, :final model):
        request.turn = request.turn.copyWith(model: model);
        emit(state.copyWith(remainingSeconds: remainingSeconds));
      case TalkText(:final text, :final isTranslation, :final isFinal):
        final full = _join(request.finals[isTranslation]!, text);
        if (full.isEmpty) return;
        if (isFinal) request.finals[isTranslation] = full;
        _show(
          request,
          isTranslation
              ? request.turn.copyWith(translation: full)
              : request.turn.copyWith(source: full),
        );
      case TalkAudio(:final pcm):
        (_voices[request.turn.id] ??= []).add(pcm);
        request.voice.add(pcm);
        if (!request.turn.canReplay) {
          _show(request, request.turn.copyWith(canReplay: true));
        }
      case TalkDone(:final remainingSeconds):
        _finish(request, remainingSeconds);
      case TalkError(reason: TalkErrorReason.insufficientCredits):
        // Everything said so far was translated, so it is heard and stays.
        _finish(request, 0);
        _notices.add(TalkNotice.outOfMinutes);
      case TalkError(:final reason):
        _fail(request, switch (reason) {
          TalkErrorReason.unsupportedLanguage => TalkNotice.unsupportedLanguage,
          TalkErrorReason.busy => TalkNotice.busy,
          _ => TalkNotice.serviceOutage,
        });
    }
  }

  void _finish(_Request request, int? remainingSeconds) {
    _end(request, remainingSeconds: remainingSeconds);
    // The server can stop a press that is still held. Its translation is heard
    // now, once the microphone is off.
    if (!request.heard && request.turn.canReplay) {
      unawaited(_hearAfterRecording(request));
    }
  }

  Future<void> _hearAfterRecording(_Request request) async {
    await request.microphone.future;
    await _stopRecording();
    if (_request == null && !isClosed) await _hear(request);
  }

  Future<void> _hear(_Request request) {
    request.heard = true;
    return _play(request.turn.id, request.voice.stream);
  }

  void _show(_Request request, TalkTurn turn) {
    request.turn = turn;
    emit(state.copyWith(turns: [..._turnsWithout(turn.id), turn]));
  }

  List<TalkTurn> _turnsWithout(int id) => [
    for (final turn in state.turns)
      if (turn.id != id) turn,
  ];

  /// Hears a turn again, or stops it.
  Future<void> replay(int turn) async {
    if (state.playing == turn) return _stopPlaying();
    final voice = _voices[turn];
    if (voice == null || !state.canSpeak) return;
    await _play(turn, Stream.fromIterable(voice));
  }

  Future<void> _play(int turn, Stream<Uint8List> voice) async {
    final play = ++_plays;
    emit(state.copyWith(playing: () => turn));
    try {
      await _player.play(voice);
    } catch (e) {
      debugPrint('[TalkTranslate] Could not play: $e');
    }
    if (!isClosed && play == _plays) emit(state.copyWith(playing: () => null));
  }

  Future<void> _stopPlaying() async {
    _plays++;
    if (state.playing != null) emit(state.copyWith(playing: () => null));
    await _player.stop();
  }

  /// The app left the screen, or something took the microphone.
  void interrupt() {
    final request = _request;
    if (request != null) return _fail(request, TalkNotice.tryAgain);
    unawaited(_stopPlaying());
  }

  void _onConnection() {
    final request = _request;
    if (request != null && !_repository.isConnected.value) {
      _fail(request, TalkNotice.tryAgain);
    }
  }

  void _onConsent() {
    if (!_consent.given.value) interrupt();
  }

  void _onCall(CallState call) {
    final inCall = _isBusy(call);
    if (inCall == state.inCall) return;
    if (inCall) interrupt();
    emit(state.copyWith(inCall: inCall));
  }

  static bool _isBusy(CallState call) =>
      call is! CallIdle && call is! CallEnded;

  bool _isCurrent(_Request request) =>
      !isClosed && identical(_request, request);

  /// Gives [request] up, and takes away what it has put on the screen.
  void _fail(_Request request, TalkNotice notice) {
    if (!_isCurrent(request)) return;
    if (request.started) _repository.cancel(request.id);
    _voices.remove(request.turn.id);
    _end(request);
    unawaited(_stopPlaying());
    emit(state.copyWith(turns: _turnsWithout(request.turn.id)));
    _notices.add(notice);
    // The server counts what it had received.
    if (request.started) unawaited(loadBalance());
  }

  void _end(_Request request, {int? remainingSeconds}) {
    if (!_isCurrent(request)) return;
    _request = null;
    _silence?.cancel();
    unawaited(request.voice.close());
    final recording = state.holding != null;
    emit(
      state.copyWith(
        holding: () => null,
        translating: false,
        remainingSeconds: remainingSeconds,
      ),
    );
    if (recording) unawaited(_stopRecording());
  }

  Future<void> _stopRecording() async {
    try {
      await _recorder.stop();
    } catch (e) {
      debugPrint('[TalkTranslate] Could not stop recording: $e');
    }
  }

  @override
  Future<void> close() async {
    final request = _request;
    if (request != null) {
      if (request.started) _repository.cancel(request.id);
      _request = null;
      unawaited(request.voice.close());
    }
    _silence?.cancel();
    _repository.isConnected.removeListener(_onConnection);
    _consent.given.removeListener(_onConsent);
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _notices.close();
    await super.close();
    await _stopRecording();
    await _recorder.dispose();
    await _player.dispose();
  }
}

/// Continues [before] with [next].
String _join(String before, String next) {
  final text = next.trim();
  if (before.isEmpty || text.isEmpty) return '$before$text';
  // Chinese and Japanese have no spaces between words.
  final last = before.runes.last, first = text.runes.first;
  return _isCjk(last) && _isCjk(first) ? '$before$text' : '$before $text';
}

bool _isCjk(int rune) =>
    (rune >= 0x3000 && rune <= 0x30FF) ||
    (rune >= 0x4E00 && rune <= 0x9FFF) ||
    (rune >= 0xFF00 && rune <= 0xFFEF);

/// How loud 16-bit PCM is, 0 to 1. Speech is around the middle.
@visibleForTesting
double loudness(Uint8List pcm) {
  final data = ByteData.sublistView(pcm);
  final samples = pcm.length ~/ 2;
  if (samples == 0) return 0;
  var sum = 0.0;
  for (var i = 0; i < samples; i++) {
    final sample = data.getInt16(i * 2, Endian.little) / 32768;
    sum += sample * sample;
  }
  // Volume is heard in decibels: -50 dB is a quiet room, -10 dB is shouting.
  final decibels = 10 * log(sum / samples + 1e-10) / ln10;
  return ((decibels + 50) / 40).clamp(0, 1).toDouble();
}
