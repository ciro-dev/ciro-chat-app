import 'package:ciro_chat_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:ciro_chat_app/features/translation/data/services/translation_consent.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _AuthLocal extends Mock implements AuthLocalDataSource {}

void main() {
  late _AuthLocal auth;
  late TranslationConsent consent;

  void logIn(String? userId) =>
      when(auth.getUserId).thenAnswer((_) async => userId);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    auth = _AuthLocal();
    logIn('u1');
    consent = TranslationConsent(auth);
  });

  test('is a no until the user allows it', () async {
    expect(consent.given.value, isFalse);
    expect(await consent.load(), isFalse);
    await consent.allow();
    expect(consent.given.value, isTrue);
  });

  test('is remembered on the phone', () async {
    await consent.allow();
    final afterRestart = TranslationConsent(auth);
    expect(afterRestart.given.value, isFalse);
    expect(await afterRestart.load(), isTrue);
    expect(afterRestart.given.value, isTrue);
  });

  test('belongs to one account', () async {
    await consent.allow();
    logIn('u2');
    expect(await consent.load(), isFalse);
    expect(consent.given.value, isFalse);
    logIn('u1');
    expect(await consent.load(), isTrue);
  });

  test('taken back stays taken back', () async {
    await consent.allow();
    await consent.takeBack();
    expect(consent.given.value, isFalse);
    expect(await TranslationConsent(auth).load(), isFalse);
  });

  test('nobody logged in means no', () async {
    logIn(null);
    await consent.allow();
    expect(await consent.load(), isFalse);
  });
}
