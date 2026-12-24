import '../../../translation/domain/entities/supported_languages.dart';

/// The two people around the phone.
enum TalkSide {
  /// The one the phone belongs to.
  me,
  other;

  TalkSide get opposite => this == me ? other : me;
}

/// The app's language when the screen can translate it, English otherwise.
String myTalkLanguage(String appLanguage) =>
    kSupportedTranslationLanguages.contains(appLanguage) ? appLanguage : 'en';

/// The other person's language: the one used last time, or a usual one when
/// there is none or it would be the same as [mine].
String otherTalkLanguage({required String mine, String? last}) =>
    last != null &&
        last != mine &&
        kSupportedTranslationLanguages.contains(last)
    ? last
    : (mine == 'en' ? 'ar' : 'en');

/// The code to listen in. Arabic speech needs a country: Egyptian on a phone
/// whose region is Egypt, Saudi on every other one.
String speechLanguage(String language, {String? region}) => language != 'ar'
    ? language
    : (region?.toUpperCase() == 'EG' ? 'ar-EG' : 'ar-SA');
