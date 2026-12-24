// The room's own events, as LiveKit sends them.
// ignore_for_file: invalid_use_of_internal_member

import 'dart:collection';

import 'package:ciro_chat_app/features/translation/data/datasources/translation_voice_datasource.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:mocktail/mocktail.dart';

class _MockRoom extends Mock implements Room {}

class _MockParticipant extends Mock implements RemoteParticipant {}

class _MockPublication extends Mock
    implements RemoteTrackPublication<RemoteAudioTrack> {}

class _FakeTrack extends Fake implements Track {}

/// Mobile task 6: the listener hears one voice, and always one.
void main() {
  const speaker = 'omar';
  const voice = 'translation-voice:omar:ar';

  late _MockRoom room;
  late EventsEmitter<RoomEvent> events;
  late Map<String, RemoteParticipant> people;
  late TranslationVoiceDataSource source;

  _MockPublication track({
    TrackSource of = TrackSource.microphone,
    bool subscribed = true,
  }) {
    final p = _MockPublication();
    when(() => p.source).thenReturn(of);
    when(() => p.subscribed).thenReturn(subscribed);
    when(p.enable).thenAnswer((_) async {});
    when(p.disable).thenAnswer((_) async {});
    return p;
  }

  void join(String identity, List<_MockPublication> tracks) {
    final p = _MockParticipant();
    when(() => p.audioTrackPublications).thenReturn(tracks);
    people[identity] = p;
  }

  Future<void> announce(String identity, _MockPublication publication) async {
    events.emit(
      TrackSubscribedEvent(
        participant: people[identity]!,
        publication: publication,
        track: _FakeTrack(),
      ),
    );
    await pumpEventQueue();
  }

  setUp(() {
    room = _MockRoom();
    events = EventsEmitter<RoomEvent>();
    people = {};
    when(() => room.events).thenReturn(events);
    when(
      () => room.remoteParticipants,
    ).thenAnswer((_) => UnmodifiableMapView(people));
    source = TranslationVoiceDataSource()..attach(room);
  });

  test('the speaker goes silent only when the voice can be heard', () async {
    final mic = track();
    final screen = track(of: TrackSource.screenShareAudio);
    join(speaker, [mic, screen]);

    source.setVoice(speaker, voice);
    verifyNever(mic.disable);

    // The voice joined, but its track is not here yet.
    join(voice, [track(subscribed: false)]);
    source.setVoice(speaker, voice);
    verifyNever(mic.disable);

    final spoken = track();
    join(voice, [spoken]);
    await announce(voice, spoken);
    verify(mic.disable).called(1);
    verifyNever(screen.disable);
    verifyNever(spoken.disable);
  });

  test('the speaker is back when the translation ends', () {
    final mic = track();
    join(speaker, [mic]);
    join(voice, [track()]);
    source.setVoice(speaker, voice);
    source.setVoice(speaker, null);
    verifyInOrder([mic.disable, mic.enable]);
  });

  test('the speaker is back when the voice leaves', () async {
    final mic = track();
    join(speaker, [mic]);
    join(voice, [track()]);
    source.setVoice(speaker, voice);

    final gone = people.remove(voice)!;
    events.emit(ParticipantDisconnectedEvent(participant: gone));
    await pumpEventQueue();
    verifyInOrder([mic.disable, mic.enable]);
  });

  test('a track that is published again goes silent too', () async {
    join(speaker, [track()]);
    join(voice, [track()]);
    source.setVoice(speaker, voice);

    final again = track();
    join(speaker, [again]);
    await announce(speaker, again);
    verify(again.disable).called(1);
  });

  test('other people keep their sound', () {
    final other = track();
    join(speaker, [track()]);
    join('sara', [other]);
    join(voice, [track()]);
    source.setVoice(speaker, voice);
    verifyNever(other.disable);
  });

  test('a track that cannot be changed does not break the call', () async {
    final mic = track();
    when(mic.disable).thenThrow(StateError('gone'));
    join(speaker, [mic]);
    join(voice, [track()]);
    source.setVoice(speaker, voice);
    await pumpEventQueue();
  });

  test('coming back from the small window keeps the voice', () {
    final mic = track();
    join(speaker, [mic]);
    join(voice, [track()]);
    source
      ..setVoice(speaker, voice)
      ..attach(room)
      ..setVoice(speaker, null);
    verifyInOrder([mic.disable, mic.enable]);
  });
}
