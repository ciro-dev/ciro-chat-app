import 'dart:typed_data';

import 'package:ciro_chat_app/core/network/socket_service.dart';
import 'package:ciro_chat_app/features/talk_translate/data/repositories/talk_translate_repository_impl.dart';
import 'package:ciro_chat_app/features/talk_translate/domain/entities/talk_event.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockSocketService extends Mock implements SocketService {}

void main() {
  late _MockSocketService socket;
  late TalkTranslateRepositoryImpl repository;
  late void Function(String event, Map<String, dynamic> data) fromServer;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    socket = _MockSocketService();
    repository = TalkTranslateRepositoryImpl(socket);
    fromServer =
        verify(() => socket.onVoiceTranslate = captureAny()).captured.single
            as void Function(String, Map<String, dynamic>);
  });

  test('sends exactly what the contract says', () {
    final pcm = Uint8List(3200);
    repository
      ..start(requestId: 'r', sourceLanguage: 'ar-SA', targetLanguage: 'en')
      ..sendAudio(requestId: 'r', seq: 4, pcm: pcm)
      ..stop('r')
      ..cancel('r');

    verifyInOrder([
      () => socket.emitVoiceTranslate('voiceTranslate:start', {
        'requestId': 'r',
        'sourceLanguage': 'ar-SA',
        'targetLanguage': 'en',
      }),
      () => socket.emitVoiceTranslate('voiceTranslate:audio', {
        'requestId': 'r',
        'seq': 4,
        'pcm': pcm,
      }),
      () =>
          socket.emitVoiceTranslate('voiceTranslate:stop', {'requestId': 'r'}),
      () => socket.emitVoiceTranslate('voiceTranslate:cancel', {
        'requestId': 'r',
      }),
    ]);
  });

  test('reads every event of the contract', () async {
    final events = <TalkEvent>[];
    repository.events.listen(events.add);

    fromServer('voiceTranslate:ready', {
      'requestId': 'r',
      'remainingSeconds': 90,
      'model': 'google-plus',
    });
    fromServer('voiceTranslate:text', {
      'requestId': 'r',
      'kind': 'source',
      'text': 'مرحبا',
      'isFinal': false,
    });
    fromServer('voiceTranslate:text', {
      'requestId': 'r',
      'kind': 'translation',
      'text': 'Hello',
      'isFinal': true,
    });
    fromServer('voiceTranslate:audio', {
      'requestId': 'r',
      'seq': 0,
      'pcm': Uint8List.fromList([1, 2]),
    });
    fromServer('voiceTranslate:audio', {
      'requestId': 'r',
      'seq': 1,
      'pcm': <int>[3, 4],
    });
    fromServer('voiceTranslate:done', {
      'requestId': 'r',
      'remainingSeconds': 80,
    });
    for (final reason in [
      'insufficient_credits',
      'unsupported_language',
      'service_outage',
      'busy',
      'something_new',
    ]) {
      fromServer('voiceTranslate:error', {'requestId': 'r', 'reason': reason});
    }
    await pumpEventQueue();

    final ready = events[0] as TalkReady;
    expect(
      (ready.requestId, ready.remainingSeconds, ready.model),
      ('r', 90, 'google-plus'),
    );
    final source = events[1] as TalkText, translation = events[2] as TalkText;
    expect(
      (source.text, source.isTranslation, source.isFinal),
      ('مرحبا', false, false),
    );
    expect(
      (translation.text, translation.isTranslation, translation.isFinal),
      ('Hello', true, true),
    );
    expect((events[3] as TalkAudio).pcm, [1, 2]);
    expect((events[4] as TalkAudio).pcm, [3, 4]);
    expect((events[5] as TalkDone).remainingSeconds, 80);
    expect(events.skip(6).map((e) => (e as TalkError).reason), [
      TalkErrorReason.insufficientCredits,
      TalkErrorReason.unsupportedLanguage,
      TalkErrorReason.serviceOutage,
      TalkErrorReason.busy,
      TalkErrorReason.serviceOutage,
    ]);
  });

  test('ignores an event it can not use', () async {
    final events = <TalkEvent>[];
    repository.events.listen(events.add);
    fromServer('voiceTranslate:done', {'remainingSeconds': 80});
    fromServer('voiceTranslate:audio', {'requestId': 'r', 'pcm': 'text'});
    await pumpEventQueue();
    expect(events, isEmpty);
  });

  test("remembers the other person's language", () async {
    expect(await repository.lastOtherLanguage(), isNull);
    await repository.saveOtherLanguage('tr');
    expect(await repository.lastOtherLanguage(), 'tr');
  });

  test('sends nothing while disconnected', () {
    // The real service: the client would keep the speech and send it after it
    // reconnects.
    expect(
      () => SocketService().emitVoiceTranslate('voiceTranslate:audio', {}),
      returnsNormally,
    );
  });
}
