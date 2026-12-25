import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/features/translation/data/services/translation_consent.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// The user's answer, without the phone's storage.
class FakeConsent implements TranslationConsent {
  FakeConsent({bool given = true}) : _given = ValueNotifier(given);

  final ValueNotifier<bool> _given;

  @override
  ValueListenable<bool> get given => _given;

  @override
  Future<bool> load() async => _given.value;

  @override
  Future<void> allow() async => _given.value = true;

  @override
  Future<void> takeBack() async => _given.value = false;
}

/// Makes [consent] the one that the question reads and writes.
void registerConsent(FakeConsent consent) {
  if (getIt.isRegistered<TranslationConsent>()) {
    getIt.unregister<TranslationConsent>();
  }
  getIt.registerSingleton<TranslationConsent>(consent);
  addTearDown(() {
    if (getIt.isRegistered<TranslationConsent>()) {
      getIt.unregister<TranslationConsent>();
    }
  });
}
