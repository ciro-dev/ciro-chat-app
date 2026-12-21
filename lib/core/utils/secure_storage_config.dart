import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Keychain items must stay readable while the phone is locked: tokens are
/// read in the background (incoming calls, push, token refresh, Watch
/// session). The plugin default (`unlocked`) makes those reads fail with
/// -25308 "User interaction is not allowed", which the app then treats as a
/// missing token and logs the user out.
const IOSOptions kSecureStorageIOSOptions = IOSOptions(
  accessibility: KeychainAccessibility.first_unlock,
);

/// Items written before [kSecureStorageIOSOptions] existed use the plugin
/// default accessibility.
const IOSOptions _legacyIOSOptions = IOSOptions();

/// One-time move of items saved with the old accessibility to the new one.
///
/// The plugin puts the accessibility level in every query, so without this
/// old items are invisible to reads (users logged out once) and writes hit
/// errSecDuplicateItem. Runs at startup, when the app is in the foreground
/// and the device is unlocked. If it fails (e.g. locked), it is retried on
/// the next launch.
Future<void> migrateSecureStorageAccessibility() async {
  if (defaultTargetPlatform != TargetPlatform.iOS) return;
  const legacy = FlutterSecureStorage(iOptions: _legacyIOSOptions);
  const current = FlutterSecureStorage(iOptions: kSecureStorageIOSOptions);
  try {
    final items = await legacy.readAll();
    for (final entry in items.entries) {
      // Same key under both accessibilities counts as a duplicate, so the
      // old item has to go first. Put it back if the new write fails.
      await legacy.delete(key: entry.key);
      try {
        await current.write(key: entry.key, value: entry.value);
      } catch (_) {
        await legacy.write(key: entry.key, value: entry.value);
        rethrow;
      }
    }
  } catch (e) {
    debugPrint('[SecureStorage] accessibility migration skipped: $e');
  }
}
