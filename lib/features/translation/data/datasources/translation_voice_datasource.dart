import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:livekit_client/livekit_client.dart';

/// Plays the translated voice in place of the speaker's own voice, on this
/// phone only. The speaker's microphone goes silent once the translated voice
/// can be heard, and comes back as soon as it can't, so the listener never sits
/// in silence. Video and captions are not touched.
@injectable
class TranslationVoiceDataSource {
  Room? _room;
  CancelListenFunc? _cancel;

  /// The participant that speaks for each translated speaker.
  final _voices = <String, String>{};
  var _silenced = <RemoteTrackPublication>{};

  void attach(Room room) {
    _cancel?.call();
    if (!identical(room, _room)) {
      _voices.clear();
      _silenced = {};
    }
    _room = room;
    // A track can be published again at any time, for example after a
    // reconnect, and a new publication starts with its sound on.
    _cancel = room.events.listen((event) {
      if (event is TrackSubscribedEvent ||
          event is TrackUnsubscribedEvent ||
          event is TrackUnpublishedEvent ||
          event is ParticipantDisconnectedEvent ||
          event is RoomReconnectedEvent) {
        _apply();
      }
    });
  }

  /// [voiceIdentity] speaks for [speakerId], or nobody does when it is `null`.
  void setVoice(String speakerId, String? voiceIdentity) {
    if (voiceIdentity == null) {
      _voices.remove(speakerId);
    } else {
      _voices[speakerId] = voiceIdentity;
    }
    _apply();
  }

  void _apply() {
    final people = _room?.remoteParticipants;
    if (people == null) return;
    final silent = {
      for (final MapEntry(key: speakerId, value: voice) in _voices.entries)
        if (people[voice]?.audioTrackPublications.any((p) => p.subscribed) ??
            false)
          for (final track
              in people[speakerId]?.audioTrackPublications ??
                  const <RemoteTrackPublication>[])
            if (track.source == TrackSource.microphone) track,
    };
    final before = _silenced;
    _silenced = silent;
    for (final track in before.difference(silent)) {
      _try(track.enable);
    }
    for (final track in silent.difference(before)) {
      _try(track.disable);
    }
  }

  Future<void> _try(Future<void> Function() change) async {
    try {
      await change();
    } catch (e) {
      debugPrint('[TranslationVoice] track change failed: $e');
    }
  }
}
