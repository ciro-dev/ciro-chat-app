import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

/// Asks for permissions, each at the moment it is needed.
class PermissionService {
  // Serializes all permission_handler requests: only one .request() call may
  // be in flight at a time. Two concurrent calls throw PlatformException.
  static Future<void>? _ongoingRequest;

  static Future<T> _serialized<T>(Future<T> Function() fn) async {
    while (_ongoingRequest != null) {
      await _ongoingRequest;
    }
    final completer = Completer<void>();
    _ongoingRequest = completer.future;
    try {
      return await fn();
    } finally {
      _ongoingRequest = null;
      completer.complete();
    }
  }

  /// Requests a single [permission] safely, serialized with all other requests.
  /// Returns true if granted. Skips the native dialog if already granted.
  static Future<bool> requestSingle(Permission permission) {
    return _serialized(() async {
      final status = await permission.status;
      if (status.isGranted) return true;
      final result = await permission.request();
      return result.isGranted;
    });
  }

  /// [requestSingle] for the microphone or the camera, when the user tapped
  /// something that cannot work without it. A refusal is answered with the way
  /// to the settings.
  static Future<bool> require(
    BuildContext context,
    Permission permission,
  ) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (await requestSingle(permission)) return true;
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            permission == Permission.camera
                ? 'permission_camera'.tr()
                : 'permission_microphone'.tr(),
          ),
          action: SnackBarAction(
            label: 'calls_open_settings'.tr(),
            onPressed: openAppSettings,
          ),
        ),
      );
    return false;
  }
}
