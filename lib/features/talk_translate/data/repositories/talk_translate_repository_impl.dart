import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/network/socket_events.dart';
import '../../../../core/network/socket_service.dart';
import '../../domain/entities/talk_event.dart';
import '../../domain/repositories/talk_translate_repository.dart';

@LazySingleton(as: TalkTranslateRepository)
class TalkTranslateRepositoryImpl implements TalkTranslateRepository {
  TalkTranslateRepositoryImpl(this._socket) {
    _socket.onVoiceTranslate = (name, data) {
      final event = talkEventFrom(name, data);
      if (event != null) _events.add(event);
    };
  }

  static const _otherLanguageKey = 'talk_translate_other_language';

  final SocketService _socket;
  final _events = StreamController<TalkEvent>.broadcast();

  @override
  Stream<TalkEvent> get events => _events.stream;

  @override
  ValueListenable<bool> get isConnected => _socket.isConnectedNotifier;

  @override
  void start({
    required String requestId,
    required String sourceLanguage,
    required String targetLanguage,
  }) => _socket.emitVoiceTranslate(SocketEvents.voiceTranslateStart, {
    'requestId': requestId,
    'sourceLanguage': sourceLanguage,
    'targetLanguage': targetLanguage,
  });

  @override
  void sendAudio({
    required String requestId,
    required int seq,
    required Uint8List pcm,
  }) => _socket.emitVoiceTranslate(SocketEvents.voiceTranslateAudio, {
    'requestId': requestId,
    'seq': seq,
    'pcm': pcm,
  });

  @override
  void stop(String requestId) => _socket.emitVoiceTranslate(
    SocketEvents.voiceTranslateStop,
    {'requestId': requestId},
  );

  @override
  void cancel(String requestId) => _socket.emitVoiceTranslate(
    SocketEvents.voiceTranslateCancel,
    {'requestId': requestId},
  );

  @override
  Future<String?> lastOtherLanguage() async =>
      (await SharedPreferences.getInstance()).getString(_otherLanguageKey);

  @override
  Future<void> saveOtherLanguage(String language) async =>
      (await SharedPreferences.getInstance()).setString(
        _otherLanguageKey,
        language,
      );
}

/// Reads one `voiceTranslate:*` event. `null` when it can't be used.
@visibleForTesting
TalkEvent? talkEventFrom(String name, Map<String, dynamic> data) {
  final id = '${data['requestId'] ?? ''}';
  if (id.isEmpty) return null;
  final seconds = data['remainingSeconds'];
  final remaining = seconds is num ? seconds.toInt() : null;
  switch (name) {
    case SocketEvents.voiceTranslateReady:
      return TalkReady(
        id,
        remainingSeconds: remaining,
        model: data['model']?.toString(),
      );
    case SocketEvents.voiceTranslateText:
      return TalkText(
        id,
        '${data['text'] ?? ''}',
        isTranslation: data['kind'] == 'translation',
        isFinal: data['isFinal'] == true,
      );
    case SocketEvents.voiceTranslateAudio:
      final pcm = _bytes(data['pcm']);
      return pcm == null ? null : TalkAudio(id, pcm);
    case SocketEvents.voiceTranslateDone:
      return TalkDone(id, remainingSeconds: remaining);
    case SocketEvents.voiceTranslateError:
      return TalkError(id, switch (data['reason']) {
        'insufficient_credits' => TalkErrorReason.insufficientCredits,
        'unsupported_language' => TalkErrorReason.unsupportedLanguage,
        'busy' => TalkErrorReason.busy,
        _ => TalkErrorReason.serviceOutage,
      });
  }
  return null;
}

Uint8List? _bytes(Object? pcm) => switch (pcm) {
  Uint8List() => pcm,
  ByteBuffer() => pcm.asUint8List(),
  List<int>() => Uint8List.fromList(pcm),
  _ => null,
};
