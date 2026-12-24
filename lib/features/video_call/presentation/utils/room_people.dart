import 'package:livekit_client/livekit_client.dart';

/// Start of the identity of a translated voice:
/// `translation-voice:{speakerId}:{language}`.
const kTranslationVoicePrefix = 'translation-voice:';

extension RoomPeople on Room {
  /// The other people in the call. The translated voice joins as one more
  /// participant, so read this instead of [remoteParticipants]: a voice has no
  /// tile, isn't counted and doesn't keep a call open. Its audio still plays.
  List<RemoteParticipant> get people => [
    for (final p in remoteParticipants.values)
      if (!p.identity.startsWith(kTranslationVoicePrefix)) p,
  ];
}
