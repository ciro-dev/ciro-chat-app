import 'package:flutter/foundation.dart';

import '../entities/talk_event.dart';

/// The server side of Talk and translate. One request is one press of a
/// button.
abstract class TalkTranslateRepository {
  Stream<TalkEvent> get events;

  ValueListenable<bool> get isConnected;

  void start({
    required String requestId,
    required String sourceLanguage,
    required String targetLanguage,
  });

  /// [pcm]: 100 ms of 16-bit mono PCM at 16 kHz. [seq] counts from 0.
  void sendAudio({
    required String requestId,
    required int seq,
    required Uint8List pcm,
  });

  /// No more audio comes. The server finishes the translation.
  void stop(String requestId);

  void cancel(String requestId);

  /// The other person's language when the screen was used last.
  Future<String?> lastOtherLanguage();

  Future<void> saveOtherLanguage(String language);
}
