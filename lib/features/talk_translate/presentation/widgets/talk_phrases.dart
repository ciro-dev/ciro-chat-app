import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/widgets.dart' show TextDirection;

import '../../domain/entities/talk_side.dart';

/// The two texts under a button that the other person reads, in every
/// language they can speak. The app itself has only Arabic and English.
const _phrases = <String, ({String hold, String release})>{
  'en': (hold: 'Hold and speak', release: 'Release to hear the translation'),
  'ar': (hold: 'اضغط مطولًا وتحدث', release: 'ارفع إصبعك لتسمع الترجمة'),
  'fr': (
    hold: 'Maintenez et parlez',
    release: 'Relâchez pour entendre la traduction',
  ),
  'es': (
    hold: 'Mantén pulsado y habla',
    release: 'Suelta para oír la traducción',
  ),
  'de': (
    hold: 'Halten und sprechen',
    release: 'Loslassen, um die Übersetzung zu hören',
  ),
  'it': (
    hold: 'Tieni premuto e parla',
    release: 'Rilascia per ascoltare la traduzione',
  ),
  'pt': (hold: 'Segure e fale', release: 'Solte para ouvir a tradução'),
  'ru': (
    hold: 'Удерживайте и говорите',
    release: 'Отпустите, чтобы услышать перевод',
  ),
  'zh': (hold: '按住说话', release: '松开即可听翻译'),
  'ja': (hold: '押しながら話す', release: '指を離すと翻訳が流れます'),
  'ko': (hold: '누른 채로 말하세요', release: '손을 떼면 번역이 들립니다'),
  'hi': (hold: 'दबाकर रखें और बोलें', release: 'अनुवाद सुनने के लिए छोड़ें'),
  'tr': (hold: 'Basılı tutup konuşun', release: 'Çeviriyi duymak için bırakın'),
};

/// "Hold and speak". The other person reads it in [language], the user in the
/// app's language.
String holdPhrase(TalkSide side, String language) =>
    side == TalkSide.me ? 'talk_translate.hold'.tr() : _phrases[language]!.hold;

/// "Release to hear the translation", for the same readers.
String releasePhrase(TalkSide side, String language) => side == TalkSide.me
    ? 'talk_translate.release'.tr()
    : _phrases[language]!.release;

/// Of the languages here, only Arabic is written from right to left.
TextDirection directionOf(String language) =>
    language == 'ar' ? TextDirection.rtl : TextDirection.ltr;
