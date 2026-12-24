import 'package:equatable/equatable.dart';

import '../../domain/entities/translation_subscription.dart';

/// Coarse, `Equatable` translation state — drives the CC-button highlight,
/// denial snackbars, and "translation unavailable" badges. Does NOT contain
/// [Caption] data; the high-frequency caption hot path lives in
/// `TranslationCubit`'s `ValueNotifier`s (data-model.md §5).
class TranslationState extends Equatable {
  /// Keyed by `speakerId`. Absence == [TranslationStatus.off].
  final Map<String, TranslationSubscription> subscriptions;

  /// Seconds of translation left, as last reported by the server. `null` until
  /// the first report.
  final int? remainingSeconds;

  const TranslationState({
    this.subscriptions = const {},
    this.remainingSeconds,
  });

  TranslationState copyWith({
    Map<String, TranslationSubscription>? subscriptions,
    int? remainingSeconds,
  }) {
    return TranslationState(
      subscriptions: subscriptions ?? this.subscriptions,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
    );
  }

  @override
  List<Object?> get props => [subscriptions, remainingSeconds];
}
