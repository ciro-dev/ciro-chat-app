import 'package:equatable/equatable.dart';

import '../../domain/entities/talk_side.dart';

/// What one person said, and its translation.
class TalkTurn extends Equatable {
  const TalkTurn({
    required this.id,
    required this.side,
    required this.sourceLanguage,
    required this.targetLanguage,
    this.source = '',
    this.translation = '',
    this.canReplay = false,
    this.model,
  });

  final int id;

  /// Who spoke.
  final TalkSide side;
  final String sourceLanguage;
  final String targetLanguage;
  final String source;
  final String translation;

  /// The translation's voice has arrived.
  final bool canReplay;

  /// The translation model. Only test accounts see it.
  final String? model;

  TalkTurn copyWith({
    String? source,
    String? translation,
    bool? canReplay,
    String? model,
  }) => TalkTurn(
    id: id,
    side: side,
    sourceLanguage: sourceLanguage,
    targetLanguage: targetLanguage,
    source: source ?? this.source,
    translation: translation ?? this.translation,
    canReplay: canReplay ?? this.canReplay,
    model: model ?? this.model,
  );

  @override
  List<Object?> get props => [
    id,
    side,
    sourceLanguage,
    targetLanguage,
    source,
    translation,
    canReplay,
    model,
  ];
}

class TalkTranslateState extends Equatable {
  const TalkTranslateState({
    this.myLanguage = 'en',
    this.otherLanguage = 'ar',
    this.turns = const [],
    this.holding,
    this.levels = const [],
    this.recorded = Duration.zero,
    this.translating = false,
    this.playing,
    this.remainingSeconds,
    this.inCall = false,
  });

  /// How many [levels] the waveform shows.
  static const levelCount = 17;

  final String myLanguage;
  final String otherLanguage;

  /// The conversation, oldest first. It is never stored.
  final List<TalkTurn> turns;

  /// Whose button is held.
  final TalkSide? holding;

  /// How loud the last speech was, 0 to 1, newest last.
  final List<double> levels;

  /// The speech of the button that is held.
  final Duration recorded;

  /// The button was let go and the translation is still arriving.
  final bool translating;

  /// The turn that is being heard.
  final int? playing;

  /// `null` until the server tells it.
  final int? remainingSeconds;

  /// A Ciro call is using the microphone.
  final bool inCall;

  bool get canSpeak => holding == null && !translating && !inCall;

  String languageOf(TalkSide side) =>
      side == TalkSide.me ? myLanguage : otherLanguage;

  TalkTranslateState copyWith({
    String? myLanguage,
    String? otherLanguage,
    List<TalkTurn>? turns,
    TalkSide? Function()? holding,
    List<double>? levels,
    Duration? recorded,
    bool? translating,
    int? Function()? playing,
    int? remainingSeconds,
    bool? inCall,
  }) => TalkTranslateState(
    myLanguage: myLanguage ?? this.myLanguage,
    otherLanguage: otherLanguage ?? this.otherLanguage,
    turns: turns ?? this.turns,
    holding: holding == null ? this.holding : holding(),
    levels: levels ?? this.levels,
    recorded: recorded ?? this.recorded,
    translating: translating ?? this.translating,
    playing: playing == null ? this.playing : playing(),
    remainingSeconds: remainingSeconds ?? this.remainingSeconds,
    inCall: inCall ?? this.inCall,
  );

  @override
  List<Object?> get props => [
    myLanguage,
    otherLanguage,
    turns,
    holding,
    levels,
    recorded,
    translating,
    playing,
    remainingSeconds,
    inCall,
  ];
}

/// Something to tell the user once.
enum TalkNotice {
  /// The press was cut off: no connection, a phone call, another app.
  tryAgain,
  offline,

  /// The button was tapped, not held.
  holdLonger,
  microphoneRefused,
  unsupportedLanguage,
  serviceOutage,
  busy,
  outOfMinutes,

  /// The user has not allowed to send voices to Google yet.
  consentNeeded,
}
