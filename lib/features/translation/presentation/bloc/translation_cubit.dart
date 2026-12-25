import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import 'package:livekit_client/livekit_client.dart';

import '../../data/services/translation_consent.dart';
import '../../domain/entities/caption.dart';
import '../../domain/entities/translation_subscription.dart';
import '../../domain/repositories/translation_repository.dart';
import 'translation_state.dart';

/// Fallback target language (spec Assumptions) when the listener's
/// device/app language isn't in the supported-languages list.
const _kFallbackTargetLanguage = 'en';

/// Transient signals for the UI to react to once (not persisted in
/// [TranslationState]) — precedent: `CallSideEvent` in `call_cubit.dart`.
sealed class TranslationSideEvent {}

/// FR-001/US3: a subscribe/unsubscribe/changeLanguage emit could not be
/// dispatched (e.g. socket disconnected) — show a non-blocking SnackBar
/// (Constitution VII).
class TranslationSocketError extends TranslationSideEvent {
  final String speakerId;
  TranslationSocketError(this.speakerId);
}

/// The server refused to translate (`translation:denied`).
class TranslationRefused extends TranslationSideEvent {
  final String reason;
  TranslationRefused(this.reason);
}

/// Translation broke after it started; the server may resume it.
class TranslationInterrupted extends TranslationSideEvent {}

/// The balance is about to run out.
class TranslationCreditsLow extends TranslationSideEvent {
  final int remainingSeconds;
  TranslationCreditsLow(this.remainingSeconds);
}

/// The balance ran out and the server stopped translating.
class TranslationCreditsExhausted extends TranslationSideEvent {}

/// Per-speaker high-water mark for FR-012 stale/out-of-order suppression.
class _SegmentTracker {
  final String segmentId;
  final int seq;
  final CaptionType type;
  const _SegmentTracker(this.segmentId, this.seq, this.type);
}

@injectable
class TranslationCubit extends Cubit<TranslationState> {
  final TranslationRepository _repository;
  final TranslationConsent _consent;

  String? _roomId;
  StreamSubscription<Caption>? _captionSubscription;

  // Auto-retry timers for `language_undetected` — keyed by speakerId.
  final Map<String, Timer> _retryTimers = {};

  /// Per-speaker caption hot path — NOT part of [TranslationState]
  /// (data-model.md §5). Caption updates call `.value =`, never `emit()`.
  final Map<String, ValueNotifier<Caption?>> _captionNotifiers = {};

  /// Ordered transcript for the subtitle overlay (FR-F02/FR-F04/FR-F05).
  /// Interim captions are updated in-place; a final caption locks its row so
  /// the next packet from that speaker opens a new row.
  final ValueNotifier<List<Caption>> transcriptList = ValueNotifier(const []);

  /// Somebody in this call has the user's own voice translated.
  ValueListenable<bool> get isOwnVoiceTranslated => _isOwnVoiceTranslated;
  final _isOwnVoiceTranslated = ValueNotifier(false);

  final Map<String, _SegmentTracker> _lastApplied = {};

  /// Speakers whose new language the server hasn't answered yet.
  final Set<String> _changingLanguage = {};

  final _sideEventController =
      StreamController<TranslationSideEvent>.broadcast();
  Stream<TranslationSideEvent> get sideEvents => _sideEventController.stream;

  TranslationCubit(this._repository, this._consent)
    : super(const TranslationState()) {
    _repository.onSubscribed =
        (
          speakerId,
          targetLanguage,
          remainingSeconds, {
          mode = TranslationMode.captions,
          voiceIdentity,
          model,
        }) {
          _changingLanguage.remove(speakerId);
          _updateSubscription(
            speakerId,
            (sub) => sub.copyWith(
              status: TranslationStatus.active,
              targetLanguage: targetLanguage,
              mode: mode,
              voiceIdentity: voiceIdentity,
              model: model,
              clearDeniedReason: true,
              clearUnavailableReason: true,
            ),
            remainingSeconds: remainingSeconds,
          );
        };

    _repository.onUnsubscribed = (_) {
      // Informational only — local state already transitioned to `off` in
      // unsubscribe() / removeSpeaker().
    };

    _repository.onDenied = (speakerId, reason) {
      if (!_isTranslating(speakerId)) return;
      // A refused language change leaves the old language running, and charged,
      // on the server. Here it is off, so end it there too.
      final roomId = _roomId;
      if (_changingLanguage.remove(speakerId) && roomId != null) {
        _repository.unsubscribe(roomId: roomId, speakerId: speakerId);
      }
      _stopTranslating(speakerId, reason);
      _sideEventController.add(TranslationRefused(reason));
    };

    _repository.onCreditsLow = (speakerId, remainingSeconds) {
      if (!_isTranslating(speakerId)) return;
      emit(state.copyWith(remainingSeconds: remainingSeconds));
      _sideEventController.add(TranslationCreditsLow(remainingSeconds));
    };

    _repository.onCreditsExhausted = (speakerId) {
      if (!_isTranslating(speakerId)) return;
      _stopTranslating(speakerId, 'insufficient_credits', remainingSeconds: 0);
      _sideEventController.add(TranslationCreditsExhausted());
    };

    _repository.onUnavailable = (speakerId, reason, transient) {
      // `language_undetected` means STT timed out waiting for speech — the
      // speaker will talk again. Auto-retry keeps the CC toggle live so the
      // user never has to manually cycle the button.
      if (reason == 'language_undetected') {
        _scheduleRetry(speakerId);
      } else if (_isTranslating(speakerId)) {
        _updateSubscription(
          speakerId,
          (sub) => sub.copyWith(
            status: TranslationStatus.unavailable,
            unavailableReason: reason,
          ),
        );
        _sideEventController.add(TranslationInterrupted());
      }
    };

    _repository.addReconnectListener(_onReconnect);
    _repository.translatedRooms.addListener(_onTranslatedRooms);
    _consent.given.addListener(_onConsent);
  }

  void _onTranslatedRooms() => _isOwnVoiceTranslated.value = _repository
      .translatedRooms
      .value
      .contains(_roomId);

  /// Stops everything when the user takes the consent back. Also without a
  /// connection: then the server has stopped by itself, and nothing is left
  /// here that starts again after a reconnect.
  void _onConsent() {
    final roomId = _roomId;
    if (_consent.given.value || roomId == null) return;
    for (final MapEntry(key: speakerId, value: sub)
        in state.subscriptions.entries.toList()) {
      if (sub.isOn) {
        _repository.unsubscribe(roomId: roomId, speakerId: speakerId);
      }
      _clearSpeaker(speakerId);
    }
  }

  bool _isTranslating(String speakerId) =>
      !isClosed && (state.subscriptions[speakerId]?.isOn ?? false);

  /// The server no longer translates [speakerId]. The chosen language is kept
  /// for the next try.
  void _stopTranslating(
    String speakerId,
    String reason, {
    int? remainingSeconds,
  }) {
    _retryTimers.remove(speakerId)?.cancel();
    _updateSubscription(
      speakerId,
      (sub) =>
          sub.copyWith(status: TranslationStatus.denied, deniedReason: reason),
      remainingSeconds: remainingSeconds,
    );
    _captionNotifiers[speakerId]?.value = null;
    _forgetCaptions(speakerId);
  }

  /// The translated voice replaces the speaker's only while the translation is
  /// active. Whatever ends it brings the speaker's own voice back.
  @override
  void onChange(Change<TranslationState> change) {
    super.onChange(change);
    final before = change.currentState.subscriptions;
    final now = change.nextState.subscriptions;
    for (final speakerId in {...before.keys, ...now.keys}) {
      final voice = now[speakerId]?.activeVoice;
      if (voice != before[speakerId]?.activeVoice) {
        _repository.setTranslatedVoice(speakerId, voice);
      }
    }
  }

  /// Asks the server for the balance, to show it next to the switch.
  Future<void> refreshBalance() async {
    final result = await _repository.remainingSeconds();
    if (isClosed) return;
    result.match(
      (_) {},
      (seconds) => emit(state.copyWith(remainingSeconds: seconds)),
    );
  }

  /// Lazily creates (or returns) the per-speaker caption notifier
  /// (data-model.md §5).
  ValueNotifier<Caption?> captionNotifier(String speakerId) =>
      _captionNotifiers.putIfAbsent(speakerId, () => ValueNotifier(null));

  /// FR-001/research.md §2: subscribes to the data layer's `Stream<Caption>`
  /// for [room]. The UI never wires a `DataReceivedEvent` handler itself.
  void attachRoom(Room room, {required String roomId}) {
    _roomId = roomId;
    _onTranslatedRooms();
    _captionSubscription?.cancel();
    _captionSubscription = _repository.attachRoom(room).listen(_onCaption);
  }

  /// Cancels the caption stream subscription (Constitution V). Does not
  /// touch `subscriptions` — that's handled by `close()`.
  void detachRoom() {
    _captionSubscription?.cancel();
    _captionSubscription = null;
  }

  void _onCaption(Caption caption) {
    final speakerId = caption.speakerId;
    final sub = state.subscriptions[speakerId];
    if (sub == null) {
      debugPrint(
        '[TranslationCubit] DROPPED — no subscription for speakerId="$speakerId". Active subscriptions: ${state.subscriptions.keys.toList()}',
      );
      return;
    }
    if (caption.targetLanguage != sub.targetLanguage) {
      debugPrint(
        '[TranslationCubit] DROPPED — language mismatch for speakerId="$speakerId": packet.targetLanguage="${caption.targetLanguage}" ≠ subscription.targetLanguage="${sub.targetLanguage}"',
      );
      return;
    }

    final tracker = _lastApplied[speakerId];
    final accept =
        tracker == null ||
        tracker.segmentId != caption.segmentId ||
        caption.type == CaptionType.final_ ||
        caption.seq >= tracker.seq;
    if (!accept) {
      debugPrint(
        '[TranslationCubit] DROPPED stale — speakerId="$speakerId" segmentId="${caption.segmentId}" seq=${caption.seq} (tracked: segId="${tracker.segmentId}" seq=${tracker.seq} type=${tracker.type})',
      );
      return;
    }

    debugPrint(
      '[TranslationCubit] ACCEPTED — speakerId="$speakerId" type=${caption.type}',
    );
    _lastApplied[speakerId] = _SegmentTracker(
      caption.segmentId,
      caption.seq,
      caption.type,
    );
    captionNotifier(speakerId).value = caption;
    _appendToTranscript(caption);
  }

  /// Appends or updates [caption] in [transcriptList] (FR-F02/FR-F04/FR-F05).
  ///
  /// - Finds the last non-final row from the same speaker and updates it in
  ///   place (interim text growing, or interim being finalized).
  /// - If no pending row exists (previous was final, or first caption from this
  ///   speaker), a new row is appended.
  /// - Caps the list at 100 rows to prevent unbounded memory growth.
  void _appendToTranscript(Caption caption) {
    final list = List<Caption>.from(transcriptList.value);

    // Scan backwards for the last in-progress (non-final) row from this speaker.
    int pendingIdx = -1;
    for (int i = list.length - 1; i >= 0; i--) {
      if (list[i].speakerId == caption.speakerId &&
          list[i].type != CaptionType.final_) {
        pendingIdx = i;
        break;
      }
    }

    if (pendingIdx >= 0) {
      list[pendingIdx] = caption; // update interim or mark as final
    } else {
      list.add(caption); // new utterance from this speaker
    }

    if (list.length > 100) list.removeRange(0, list.length - 100);
    transcriptList.value = list;
  }

  /// FR-001: enables translation for [speakerId] into [targetLanguage].
  /// Advances to `pending` only on a successful dispatch (`Right`); on
  /// `Left` the prior status is left unchanged and a [TranslationSocketError]
  /// side event is emitted (Constitution VII). Does nothing without the
  /// user's [TranslationConsent].
  void subscribe({
    required String speakerId,
    required String targetLanguage,
    TranslationMode mode = TranslationMode.captions,
  }) {
    final roomId = _roomId;
    if (roomId == null || !_consent.given.value) return;
    _repository
        .subscribe(
          roomId: roomId,
          speakerId: speakerId,
          targetLanguage: targetLanguage,
          mode: mode,
        )
        .match(
          (_) => _sideEventController.add(TranslationSocketError(speakerId)),
          (_) {
            final updated = Map<String, TranslationSubscription>.from(
              state.subscriptions,
            );
            updated[speakerId] = TranslationSubscription(
              speakerId: speakerId,
              targetLanguage: targetLanguage,
              status: TranslationStatus.pending,
              mode: mode,
            );
            emit(state.copyWith(subscriptions: updated));
          },
        );
  }

  /// FR-002/FR-013: disables translation for [speakerId], clearing its
  /// caption notifier and removing it from [TranslationState.subscriptions].
  void unsubscribe(String speakerId) {
    final roomId = _roomId;
    if (roomId == null) return;
    _repository
        .unsubscribe(roomId: roomId, speakerId: speakerId)
        .match(
          (_) => _sideEventController.add(TranslationSocketError(speakerId)),
          (_) => _clearSpeaker(speakerId),
        );
  }

  /// US3: re-points [speakerId]'s translation to [targetLanguage], or switches
  /// between text and voice, re-entering `pending` until the next
  /// `translation:subscribed`.
  void changeLanguage({
    required String speakerId,
    required String targetLanguage,
    TranslationMode mode = TranslationMode.captions,
  }) {
    final roomId = _roomId;
    final current = state.subscriptions[speakerId];
    if (roomId == null || current == null || !_consent.given.value) return;
    _repository
        .changeLanguage(
          roomId: roomId,
          speakerId: speakerId,
          targetLanguage: targetLanguage,
          mode: mode,
        )
        .match(
          (_) => _sideEventController.add(TranslationSocketError(speakerId)),
          (_) {
            final updated = Map<String, TranslationSubscription>.from(
              state.subscriptions,
            );
            _changingLanguage.add(speakerId);
            updated[speakerId] = current.copyWith(
              targetLanguage: targetLanguage,
              status: TranslationStatus.pending,
              mode: mode,
              clearDeniedReason: true,
              clearUnavailableReason: true,
            );
            emit(state.copyWith(subscriptions: updated));
          },
        );
  }

  /// FR-001/US3: resolves the target language to pre-select when a listener
  /// opens the toggle for [speakerId] — the speaker's existing selection if
  /// any, else [deviceLanguageCode] if supported, else the configured
  /// fallback ("en").
  String resolveTargetLanguage(
    String speakerId, {
    required String deviceLanguageCode,
    required List<String> supportedLanguages,
  }) {
    final existing = state.subscriptions[speakerId]?.targetLanguage;
    if (existing != null) return existing;
    if (supportedLanguages.contains(deviceLanguageCode))
      return deviceLanguageCode;
    return _kFallbackTargetLanguage;
  }

  /// FR-013: local cleanup when [speakerId] leaves the call — removes its
  /// subscription entry, disposes/clears its caption notifier, and
  /// best-effort emits `translation:unsubscribe`.
  void removeSpeaker(String speakerId) {
    final sub = state.subscriptions[speakerId];
    if (sub == null) return;
    final roomId = _roomId;
    if (roomId != null && sub.isOn) {
      _repository.unsubscribe(roomId: roomId, speakerId: speakerId);
    }
    _clearSpeaker(speakerId);
  }

  void _clearSpeaker(String speakerId) {
    _retryTimers.remove(speakerId)?.cancel();
    final updated = Map<String, TranslationSubscription>.from(
      state.subscriptions,
    )..remove(speakerId);
    emit(state.copyWith(subscriptions: updated));
    _captionNotifiers.remove(speakerId)?.dispose();
    _changingLanguage.remove(speakerId);
    _forgetCaptions(speakerId);
  }

  void _forgetCaptions(String speakerId) {
    _lastApplied.remove(speakerId);
    final filtered = transcriptList.value
        .where((c) => c.speakerId != speakerId)
        .toList();
    if (filtered.length != transcriptList.value.length) {
      transcriptList.value = filtered;
    }
  }

  /// FR-016: on socket reconnect, re-emits `translation:subscribe` for every
  /// speaker that was `pending`/`active`/`unavailable` before the drop, using
  /// their last-selected `targetLanguage`, and sets `status = pending`.
  void _onReconnect() {
    final roomId = _roomId;
    if (roomId == null) return;
    final updated = <String, TranslationSubscription>{};
    for (final entry in state.subscriptions.entries) {
      final sub = entry.value;
      if (sub.isOn) {
        _repository.subscribe(
          roomId: roomId,
          speakerId: entry.key,
          targetLanguage: sub.targetLanguage,
          mode: sub.mode,
        );
        updated[entry.key] = sub.copyWith(
          status: TranslationStatus.pending,
          clearUnavailableReason: true,
        );
      } else {
        updated[entry.key] = sub;
      }
    }
    emit(state.copyWith(subscriptions: updated));
  }

  /// Schedules a silent re-subscribe for [speakerId] after 2 seconds.
  /// Called when `translation_unavailable` arrives with `language_undetected`
  /// — the speaker was silent and STT timed out; status stays `active` so
  /// the CC toggle stays lit and the user sees no interruption.
  void _scheduleRetry(String speakerId) {
    _retryTimers[speakerId]?.cancel();
    _retryTimers[speakerId] = Timer(const Duration(seconds: 2), () {
      _retryTimers.remove(speakerId);
      final sub = state.subscriptions[speakerId];
      final roomId = _roomId;
      if (sub == null || roomId == null || !sub.isOn) return;
      _repository
          .subscribe(
            roomId: roomId,
            speakerId: speakerId,
            targetLanguage: sub.targetLanguage,
            mode: sub.mode,
          )
          .fold(
            (_) => _updateSubscription(
              speakerId,
              (s) => s.copyWith(
                status: TranslationStatus.unavailable,
                unavailableReason: 'language_undetected',
              ),
            ),
            (_) {
              // Emit dispatched — status stays active; next `subscribed` ACK
              // confirms the retry. No state change needed here.
            },
          );
    });
  }

  void _updateSubscription(
    String speakerId,
    TranslationSubscription Function(TranslationSubscription) update, {
    int? remainingSeconds,
  }) {
    final current = state.subscriptions[speakerId];
    if (current == null || isClosed) return;
    final updated = Map<String, TranslationSubscription>.from(
      state.subscriptions,
    );
    updated[speakerId] = update(current);
    emit(
      state.copyWith(
        subscriptions: updated,
        remainingSeconds: remainingSeconds,
      ),
    );
  }

  @override
  Future<void> close() {
    if (isClosed) return super.close();

    _captionSubscription?.cancel();
    for (final t in _retryTimers.values) {
      t.cancel();
    }
    _retryTimers.clear();
    _repository.removeReconnectListener(_onReconnect);
    _repository.translatedRooms.removeListener(_onTranslatedRooms);
    _consent.given.removeListener(_onConsent);

    final roomId = _roomId;
    if (roomId != null) {
      for (final entry in state.subscriptions.entries) {
        if (entry.value.isOn) {
          _repository.unsubscribe(roomId: roomId, speakerId: entry.key);
        }
        if (entry.value.activeVoice != null) {
          _repository.setTranslatedVoice(entry.key, null);
        }
      }
    }

    for (final notifier in _captionNotifiers.values) {
      notifier.dispose();
    }
    transcriptList.dispose();
    _isOwnVoiceTranslated.dispose();
    _sideEventController.close();
    return super.close();
  }
}
