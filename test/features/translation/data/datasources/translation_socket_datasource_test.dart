import 'package:ciro_chat_app/core/network/socket_service.dart';
import 'package:ciro_chat_app/features/translation/data/datasources/translation_socket_datasource.dart';
import 'package:ciro_chat_app/features/translation/domain/entities/translation_subscription.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockSocketService extends Mock implements SocketService {}

void main() {
  late _MockSocketService socket;
  late TranslationSocketDataSource source;

  setUp(() {
    socket = _MockSocketService();
    source = TranslationSocketDataSource(socket);
  });

  test('sends the mode with the names of the contract', () {
    source.subscribe(
      roomId: 'r',
      speakerId: 's',
      targetLanguage: 'ar',
      mode: TranslationMode.voice,
    );
    source.changeLanguage(
      roomId: 'r',
      speakerId: 's',
      targetLanguage: 'ar',
      mode: TranslationMode.captions,
    );
    verify(
      () => socket.emitTranslationSubscribe(
        roomId: 'r',
        speakerId: 's',
        targetLanguage: 'ar',
        mode: 'voice',
      ),
    ).called(1);
    verify(
      () => socket.emitTranslationChangeLanguage(
        roomId: 'r',
        speakerId: 's',
        targetLanguage: 'ar',
        mode: 'captions',
      ),
    ).called(1);
  });

  test('reads mode, voice and model, and does without them', () {
    late void Function(Map<String, dynamic>) server;
    when(() => socket.onTranslationSubscribed = any()).thenAnswer((i) {
      server = i.positionalArguments.first as dynamic;
      return null;
    });
    final got = <List<Object?>>[];
    source.onSubscribed =
        (
          speakerId,
          targetLanguage,
          remainingSeconds, {
          mode = TranslationMode.captions,
          voiceIdentity,
          model,
        }) => got.add([
          speakerId,
          targetLanguage,
          remainingSeconds,
          mode,
          voiceIdentity,
          model,
        ]);

    server({
      'speakerId': 's',
      'targetLanguage': 'ar',
      'remainingSeconds': 90,
      'mode': 'voice',
      'voiceIdentity': 'translation-voice:s:ar',
      'model': 'model-x',
    });
    server({'speakerId': 's', 'targetLanguage': 'ar', 'remainingSeconds': 90});
    expect(got, [
      [
        's',
        'ar',
        90,
        TranslationMode.voice,
        'translation-voice:s:ar',
        'model-x',
      ],
      ['s', 'ar', 90, TranslationMode.captions, null, null],
    ]);
  });
}
