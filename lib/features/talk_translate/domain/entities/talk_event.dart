import 'dart:typed_data';

/// What the server sends back about one press of a button.
sealed class TalkEvent {
  const TalkEvent(this.requestId);

  final String requestId;
}

/// The server is listening.
class TalkReady extends TalkEvent {
  const TalkReady(super.requestId, {this.remainingSeconds, this.model});

  final int? remainingSeconds;

  /// Only test accounts receive it.
  final String? model;
}

/// Words of the speech, or of its translation.
class TalkText extends TalkEvent {
  const TalkText(
    super.requestId,
    this.text, {
    required this.isTranslation,
    required this.isFinal,
  });

  final String text;
  final bool isTranslation;

  /// The next text continues after this one. Until then it replaces it.
  final bool isFinal;
}

/// The translation's voice: 16-bit mono PCM at 24 kHz.
class TalkAudio extends TalkEvent {
  const TalkAudio(super.requestId, this.pcm);

  final Uint8List pcm;
}

/// Everything has arrived.
class TalkDone extends TalkEvent {
  const TalkDone(super.requestId, {this.remainingSeconds});

  final int? remainingSeconds;
}

enum TalkErrorReason {
  /// What was said before the balance ran out has been translated.
  insufficientCredits,
  unsupportedLanguage,
  serviceOutage,
  busy,
}

class TalkError extends TalkEvent {
  const TalkError(super.requestId, this.reason);

  final TalkErrorReason reason;
}
