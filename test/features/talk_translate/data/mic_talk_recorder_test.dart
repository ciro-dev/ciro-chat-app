import 'dart:async';
import 'dart:typed_data';

import 'package:ciro_chat_app/features/talk_translate/data/services/mic_talk_recorder.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:record/record.dart';

/// Plays the phone's part of the `record` package.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;
  late MockStreamHandlerEventSink microphone, states;
  late MicTalkRecorder recorder;

  setUp(() {
    calls = [];
    recorder = MicTalkRecorder();
    messenger.setMockMethodCallHandler(
      const MethodChannel('com.llfbandit.record/messages'),
      (call) async {
        calls.add(call);
        if (call.method != 'create') return null;
        final id = (call.arguments as Map)['recorderId'];
        messenger
          ..setMockStreamHandler(
            EventChannel('com.llfbandit.record/eventsRecord/$id'),
            MockStreamHandler.inline(onListen: (_, sink) => microphone = sink),
          )
          ..setMockStreamHandler(
            EventChannel('com.llfbandit.record/events/$id'),
            MockStreamHandler.inline(onListen: (_, sink) => states = sink),
          );
        return null;
      },
    );
  });

  test('records 16-bit mono PCM at 16 kHz', () async {
    final sound = await recorder.start();
    final heard = <int>[];
    var closed = false;
    sound.listen(heard.addAll, onDone: () => closed = true);
    final config =
        calls.singleWhere((c) => c.method == 'startStream').arguments as Map;
    expect(config['encoder'], AudioEncoder.pcm16bits.name);
    expect(config['sampleRate'], 16000);
    expect(config['numChannels'], 1);

    microphone.success(Uint8List.fromList([1, 2, 3]));
    await pumpEventQueue();
    await recorder.stop();
    expect(heard, [1, 2, 3]);
    expect(closed, isTrue);
  });

  test('says when something else takes the microphone', () async {
    var interruptions = 0;
    recorder.interruptions.listen((_) => interruptions++);
    (await recorder.start()).listen((_) {});
    await pumpEventQueue();
    states.success(RecordState.record.index);
    await pumpEventQueue();
    expect(interruptions, 0);
    states.success(RecordState.pause.index);
    await pumpEventQueue();
    expect(interruptions, 1);
  });

  test('stops and closes without ever recording', () async {
    await recorder.stop();
    await recorder.dispose();
    expect(calls, isEmpty);
  });
}
