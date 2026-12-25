import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';
import 'package:livekit_client/livekit_client.dart';
import '../../../../core/error/failures.dart';
import '../entities/caption.dart';
import '../entities/translation_subscription.dart';

/// Translation feature data boundary (Constitution I) — the presentation
/// layer only ever sees [Caption] entities and [Either]/callback results,
/// never raw `DataReceivedEvent`s or socket payloads.
abstract class TranslationRepository {
  /// Begins listening for caption packets on [room]'s data channel.
  /// Returns a stream of parsed captions already filtered to
  /// `topic == "translation"`. The data layer owns the underlying LiveKit
  /// listener.
  Stream<Caption> attachRoom(Room room);

  /// Sends `translation:subscribe`. `Left(SocketFailure)` if the emit cannot
  /// be dispatched (e.g. socket disconnected); `Right(unit)` on successful
  /// dispatch. The eventual outcome arrives via [onSubscribed]/[onDenied].
  Either<Failure, Unit> subscribe({
    required String roomId,
    required String speakerId,
    required String targetLanguage,
    required TranslationMode mode,
  });

  /// Sends `translation:unsubscribe`.
  Either<Failure, Unit> unsubscribe({
    required String roomId,
    required String speakerId,
  });

  /// Sends `translation:changeLanguage`.
  Either<Failure, Unit> changeLanguage({
    required String roomId,
    required String speakerId,
    required String targetLanguage,
    required TranslationMode mode,
  });

  /// `translation:subscribed` — `pending -> active`.
  set onSubscribed(
    void Function(
      String speakerId,
      String targetLanguage,
      int remainingSeconds, {
      TranslationMode mode,
      String? voiceIdentity,
      String? model,
    })?
    cb,
  );

  /// Plays [voiceIdentity] in place of [speakerId]'s own voice, on this phone
  /// only. `null` brings the own voice back.
  void setTranslatedVoice(String speakerId, String? voiceIdentity);

  /// `translation:unsubscribed` — confirms `-> off` (informational only).
  set onUnsubscribed(void Function(String speakerId)? cb);

  /// `translation:denied` — `pending -> denied`.
  set onDenied(void Function(String speakerId, String reason)? cb);

  /// `translation_unavailable` — `active -> unavailable`.
  set onUnavailable(
    void Function(String speakerId, String reason, bool transient)? cb,
  );

  /// `credits_low` — the balance is about to run out.
  set onCreditsLow(void Function(String speakerId, int remainingSeconds)? cb);

  /// `credits_exhausted` — the server stopped translating the speaker.
  set onCreditsExhausted(void Function(String speakerId)? cb);

  /// The calls in which somebody has this user's own voice translated now.
  ValueListenable<Set<String>> get translatedRooms;

  /// The seconds of translation the listener has left.
  Future<Either<Failure, int>> remainingSeconds();

  /// FR-016 reconnect auto-resume — forwards `SocketService`'s multicast
  /// reconnect API so the Cubit never touches `SocketService` directly.
  void addReconnectListener(void Function() cb);

  void removeReconnectListener(void Function() cb);
}
