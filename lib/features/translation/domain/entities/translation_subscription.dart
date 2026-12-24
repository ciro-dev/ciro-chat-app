import 'package:equatable/equatable.dart';

/// State machine for a listener's per-speaker translation toggle.
///
/// ```text
/// off --(user enables)--> pending
/// pending --(translation:subscribed)--> active
/// pending --(translation:denied)--> denied
/// active --(user changes language)--> pending
/// active --(translation_unavailable)--> unavailable
/// unavailable --(translation:subscribed)--> active
/// {pending, active, denied, unavailable} --(user disables)--> off
/// {pending, active, unavailable} --(speaker leaves call)--> off
/// ```
enum TranslationStatus { off, pending, active, denied, unavailable }

/// What the listener gets: captions only, or also a translated voice in place
/// of the speaker's. The names are the ones the server uses.
enum TranslationMode {
  captions,
  voice;

  static TranslationMode fromWire(Object? wire) =>
      wire == voice.name ? voice : captions;
}

/// A listener's translation toggle/status for one speaker.
class TranslationSubscription extends Equatable {
  final String speakerId;
  final String targetLanguage;
  final TranslationStatus status;
  final TranslationMode mode;

  /// The participant that speaks the translation, in [TranslationMode.voice].
  final String? voiceIdentity;

  /// The model behind the translation. Only test accounts receive it.
  final String? model;

  /// Set when [status] == [TranslationStatus.unavailable]:
  /// `language_undetected` | `unsupported_language` | `service_outage`.
  final String? unavailableReason;

  /// Set when [status] == [TranslationStatus.denied]:
  /// `insufficient_credits` | `not_a_participant` | `unsupported_language` |
  /// `unauthenticated` | `voice_not_supported`.
  final String? deniedReason;

  const TranslationSubscription({
    required this.speakerId,
    required this.targetLanguage,
    required this.status,
    this.mode = TranslationMode.captions,
    this.voiceIdentity,
    this.model,
    this.unavailableReason,
    this.deniedReason,
  });

  /// Whether translation is on for the listener. A refused one is off, so it
  /// can be tried again.
  bool get isOn =>
      status == TranslationStatus.pending ||
      status == TranslationStatus.active ||
      status == TranslationStatus.unavailable;

  /// Who speaks for this speaker now, if anyone does.
  String? get activeVoice =>
      status == TranslationStatus.active && mode == TranslationMode.voice
      ? voiceIdentity
      : null;

  TranslationSubscription copyWith({
    String? speakerId,
    String? targetLanguage,
    TranslationStatus? status,
    TranslationMode? mode,
    String? voiceIdentity,
    String? model,
    String? unavailableReason,
    String? deniedReason,
    bool clearUnavailableReason = false,
    bool clearDeniedReason = false,
  }) {
    return TranslationSubscription(
      speakerId: speakerId ?? this.speakerId,
      targetLanguage: targetLanguage ?? this.targetLanguage,
      status: status ?? this.status,
      mode: mode ?? this.mode,
      voiceIdentity: voiceIdentity ?? this.voiceIdentity,
      model: model ?? this.model,
      unavailableReason: clearUnavailableReason
          ? null
          : (unavailableReason ?? this.unavailableReason),
      deniedReason: clearDeniedReason
          ? null
          : (deniedReason ?? this.deniedReason),
    );
  }

  @override
  List<Object?> get props => [
    speakerId,
    targetLanguage,
    status,
    mode,
    voiceIdentity,
    model,
    unavailableReason,
    deniedReason,
  ];
}
