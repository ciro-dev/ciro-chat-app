import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../auth/data/datasources/auth_local_data_source.dart';

/// Whether the user allowed to send voices to Google for a translation. No
/// translation starts without it, and a running one stops when it is taken
/// back.
@lazySingleton
class TranslationConsent {
  TranslationConsent(this._authLocal);

  final AuthLocalDataSource _authLocal;
  final _given = ValueNotifier(false);

  /// The answer of the account that [load] read last. No until then.
  ValueListenable<bool> get given => _given;

  /// Another account on the same phone is asked again.
  Future<String?> _key() async {
    final userId = await _authLocal.getUserId();
    return userId == null ? null : 'translation_agreed_$userId';
  }

  /// Reads the answer of the account that is logged in now.
  Future<bool> load() async {
    final key = await _key();
    final prefs = await SharedPreferences.getInstance();
    return _given.value = key != null && (prefs.getBool(key) ?? false);
  }

  Future<void> allow() async {
    final key = await _key();
    if (key == null) return;
    await (await SharedPreferences.getInstance()).setBool(key, true);
    _given.value = true;
  }

  Future<void> takeBack() async {
    _given.value = false;
    final key = await _key();
    if (key == null) return;
    await (await SharedPreferences.getInstance()).remove(key);
  }
}
