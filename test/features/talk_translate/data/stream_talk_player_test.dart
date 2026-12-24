import 'dart:async';
import 'dart:typed_data';

import 'package:ciro_chat_app/features/talk_translate/data/services/stream_talk_player.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sound/flutter_sound.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockPlayer extends Mock implements FlutterSoundPlayer {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _MockPlayer sound;
  late StreamTalkPlayer player;
  late List<int> fed;

  setUpAll(() {
    registerFallbackValue(Uint8List(0));
    registerFallbackValue(Codec.pcm16);
  });

  setUp(() {
    // The system side of the sound session.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('com.ryanheise.audio_session'),
          (_) async => null,
        );
    sound = _MockPlayer();
    fed = [];
    when(() => sound.openPlayer()).thenAnswer((_) async => sound);
    when(() => sound.stopPlayer()).thenAnswer((_) async {});
    when(() => sound.closePlayer()).thenAnswer((_) async {});
    when(
      () => sound.startPlayerFromStream(
        codec: any(named: 'codec'),
        interleaved: any(named: 'interleaved'),
        numChannels: any(named: 'numChannels'),
        sampleRate: any(named: 'sampleRate'),
        bufferSize: any(named: 'bufferSize'),
      ),
    ).thenAnswer((_) async {});
    when(() => sound.feedUint8FromStream(any())).thenAnswer((call) async {
      final chunk = call.positionalArguments.single as Uint8List;
      fed.addAll(chunk);
      return chunk.length;
    });
    player = StreamTalkPlayer.withPlayer(sound);
  });

  Uint8List bytes(int length, int value) =>
      Uint8List(length)..fillRange(0, length, value);

  test('plays the voice at 24 kHz while it is still arriving', () async {
    final voice = StreamController<Uint8List>()..add(bytes(5000, 1));
    var ended = false;
    final playing = player.play(voice.stream).then((_) => ended = true);
    await pumpEventQueue();
    verify(
      () => sound.startPlayerFromStream(
        codec: Codec.pcm16,
        interleaved: true,
        numChannels: 1,
        sampleRate: 24000,
        bufferSize: any(named: 'bufferSize'),
      ),
    ).called(1);
    expect(fed, hasLength(4800));
    expect(ended, isFalse);

    voice.add(bytes(5001, 2));
    await pumpEventQueue();
    expect(fed, hasLength(9600));

    unawaited(voice.close());
    await playing;
    // The odd piece did not shift the samples, and silence follows the end.
    expect(fed.take(5000), everyElement(1));
    expect(fed.skip(5000).take(5001), everyElement(2));
    expect(fed.skip(10001), everyElement(0));
    expect(fed.length, greaterThan(10001));
    verify(() => sound.stopPlayer()).called(1);
  });

  test('stop ends it at once, even while it waits for more', () async {
    final voice = StreamController<Uint8List>()..add(bytes(4800, 1));
    final playing = player.play(voice.stream);
    await pumpEventQueue();
    await player.stop();
    await playing;
    verify(() => sound.stopPlayer()).called(1);
    voice.add(bytes(4800, 2));
    await pumpEventQueue();
    expect(fed, hasLength(4800));
  });

  test('stop ends it while the speaker is full', () async {
    when(
      () => sound.feedUint8FromStream(any()),
    ).thenAnswer((_) => Completer<int>().future);
    final playing = player.play(Stream.value(bytes(9600, 1)));
    await pumpEventQueue();
    await player.stop();
    await playing;
    verify(() => sound.stopPlayer()).called(1);
  });

  test('a new voice replaces the one that is playing', () async {
    final first = player.play(StreamController<Uint8List>().stream);
    final second = player.play(Stream.value(bytes(4800, 2)));
    await first;
    await second;
    expect(fed.first, 2);
  });

  test('opens nothing when no voice comes', () async {
    await player.play(const Stream.empty());
    verifyNever(() => sound.openPlayer());
    await player.dispose();
  });

  test('a speaker that fails does not block the next voice', () async {
    when(() => sound.openPlayer()).thenThrow(Exception('no speaker'));
    await expectLater(
      player.play(Stream.value(bytes(4800, 1))),
      throwsException,
    );
    when(() => sound.openPlayer()).thenAnswer((_) async => sound);
    await player.play(Stream.value(bytes(4800, 3)));
    expect(fed.first, 3);
  });
}
