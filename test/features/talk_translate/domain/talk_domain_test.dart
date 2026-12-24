import 'dart:typed_data';

import 'package:ciro_chat_app/features/talk_translate/domain/entities/talk_side.dart';
import 'package:ciro_chat_app/features/talk_translate/domain/services/pcm_chunker.dart';
import 'package:ciro_chat_app/features/talk_translate/presentation/widgets/talk_phrases.dart';
import 'package:ciro_chat_app/features/translation/domain/entities/supported_languages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PcmChunker', () {
    test('cuts pieces of any size into even chunks, in order', () {
      final chunker = PcmChunker(4);
      Uint8List bytes(List<int> values) => Uint8List.fromList(values);

      expect(chunker.add(bytes([1, 2, 3])), isEmpty);
      expect(chunker.add(bytes([4, 5])), [
        [1, 2, 3, 4],
      ]);
      expect(chunker.add(bytes([6, 7, 8, 9, 10, 11, 12, 13])), [
        [5, 6, 7, 8],
        [9, 10, 11, 12],
      ]);
      // The end of the speech is not lost: silence fills the last chunk.
      expect(chunker.flush(), [13, 0, 0, 0]);
      expect(chunker.flush(), isNull);
    });
  });

  group('languages', () {
    test('Arabic is listened to by country', () {
      expect(speechLanguage('ar', region: 'EG'), 'ar-EG');
      expect(speechLanguage('ar', region: 'SA'), 'ar-SA');
      expect(speechLanguage('ar', region: 'US'), 'ar-SA');
      expect(speechLanguage('ar'), 'ar-SA');
      expect(speechLanguage('en', region: 'EG'), 'en');
    });

    test('the other person starts with a language that is not mine', () {
      expect(otherTalkLanguage(mine: 'ar'), 'en');
      expect(otherTalkLanguage(mine: 'en'), 'ar');
      expect(otherTalkLanguage(mine: 'ar', last: 'tr'), 'tr');
      // The app was in English last time, and the other person spoke Arabic.
      expect(otherTalkLanguage(mine: 'ar', last: 'ar'), 'en');
      expect(otherTalkLanguage(mine: 'ar', last: 'xx'), 'en');
    });

    test('the other person can read their button in every language', () {
      final texts = {
        for (final code in kSupportedTranslationLanguages) ...[
          holdPhrase(TalkSide.other, code),
          releasePhrase(TalkSide.other, code),
        ],
      };
      expect(texts, hasLength(kSupportedTranslationLanguages.length * 2));
    });
  });
}
