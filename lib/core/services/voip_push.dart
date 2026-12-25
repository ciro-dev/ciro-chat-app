import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The iPhone side of calls that ring while the app is closed (PushKit, see
/// `AppDelegate.swift`). On Android nothing here does anything.
abstract final class VoipPush {
  static const channel = MethodChannel('ciro/voip');

  /// The PushKit token of this phone, or null when there is none yet.
  static Future<String?> token() => _ask<String>('token');

  /// Calls [listener] each time the phone gets a new token.
  static void onToken(void Function(String token)? listener) {
    if (!Platform.isIOS) return;
    channel.setMethodCallHandler(
      listener == null
          ? null
          : (call) async {
              final token = call.arguments;
              if (call.method == 'token' && token is String) listener(token);
            },
    );
  }

  /// The calls that the user declined while the app was still starting. Each
  /// one is given once.
  static Future<List<String>> takeDeclined() async => await _ask<List<Object?>>(
    'takeDeclined',
  ).then((ids) => [for (final id in ids ?? const []) '$id'.toLowerCase()]);

  static Future<T?> _ask<T>(String method) async {
    if (!Platform.isIOS) return null;
    try {
      return await channel.invokeMethod<T>(method);
    } catch (e) {
      debugPrint('[VoipPush] $method failed: $e');
      return null;
    }
  }
}
