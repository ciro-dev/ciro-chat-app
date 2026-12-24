import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_sound/flutter_sound.dart';
import 'package:injectable/injectable.dart';

import '../../domain/services/pcm_chunker.dart';
import '../../domain/services/talk_audio.dart';

@Injectable(as: TalkPlayer)
class StreamTalkPlayer implements TalkPlayer {
  StreamTalkPlayer();

  @visibleForTesting
  StreamTalkPlayer.withPlayer(FlutterSoundPlayer player) : _player = player;

  static const _sampleRate = 24000;

  /// 100 ms of audio.
  static const _chunkBytes = 4800;

  /// After the last chunk is handed over, the phone still holds up to this
  /// much sound (four chunks on iOS) that it has not played.
  static const _tail = Duration(milliseconds: 600);

  /// Created by the first [play]: it opens a channel to the platform.
  FlutterSoundPlayer? _player;
  AudioSession? _session;
  StreamSubscription<AudioInterruptionEvent>? _interruptions;
  Completer<void>? _stopped;
  Future<void> _playing = Future.value();

  @override
  Future<void> play(Stream<Uint8List> audio) {
    // Nothing is awaited before these are set, so of two calls in a row the
    // second one stops the first.
    final before = stop();
    final stopped = _stopped = Completer<void>();
    final playing = before.then((_) => _play(audio, stopped));
    // [stop] waits for the end of the sound and does not care how it ended.
    _playing = playing.then((_) {}, onError: (Object _) {});
    return playing;
  }

  Future<void> _play(Stream<Uint8List> audio, Completer<void> stopped) async {
    if (stopped.isCompleted) return;
    final chunker = PcmChunker(_chunkBytes);
    final pieces = StreamIterator(audio);
    final ended = stopped.future.then((_) => false);
    FlutterSoundPlayer? player;
    var heardAll = false;
    try {
      while (await Future.any([pieces.moveNext(), ended])) {
        player ??= await _open();
        for (final chunk in chunker.add(pieces.current)) {
          if (stopped.isCompleted) return;
          await Future.any([player.feedUint8FromStream(chunk), ended]);
        }
      }
      if (player == null || stopped.isCompleted) return;
      final last = chunker.flush();
      // Android plays a chunk once its buffer is full, so silence follows the
      // last words and pushes them out.
      for (final chunk in [?last, Uint8List(_chunkBytes * 2)]) {
        await Future.any([player.feedUint8FromStream(chunk), ended]);
      }
      await Future.any([Future<void>.delayed(_tail), ended]);
      heardAll = !stopped.isCompleted;
    } finally {
      unawaited(pieces.cancel());
      await player?.stopPlayer();
      if (heardAll) await _release();
    }
  }

  Future<FlutterSoundPlayer> _open() async {
    final session = _session ??= await AudioSession.instance;
    _interruptions ??= session.interruptionEventStream.listen((event) {
      if (event.begin) unawaited(stop());
    });
    // Recording leaves iOS in a mode for microphone and speaker together.
    await session.configure(const AudioSessionConfiguration.speech());
    await session.setActive(true);
    final player = _player ??= FlutterSoundPlayer();
    await player.openPlayer();
    await player.startPlayerFromStream(
      codec: Codec.pcm16,
      interleaved: true,
      numChannels: 1,
      sampleRate: _sampleRate,
      bufferSize: 8192,
    );
    return player;
  }

  /// Lets the music of another app go on.
  Future<void> _release() async {
    try {
      await _session?.setActive(
        false,
        avAudioSessionSetActiveOptions:
            AVAudioSessionSetActiveOptions.notifyOthersOnDeactivation,
      );
    } catch (e) {
      // iOS refuses while another part of the app still uses the sound.
      debugPrint('[TalkPlayer] Could not release the sound session: $e');
    }
  }

  // The sound session stays open here, because the microphone is often next
  // and closing it would cost the first word.
  @override
  Future<void> stop() async {
    final stopped = _stopped;
    if (stopped != null && !stopped.isCompleted) stopped.complete();
    await _playing;
  }

  @override
  Future<void> dispose() async {
    await stop();
    await _interruptions?.cancel();
    await _player?.closePlayer();
    await _release();
  }
}
