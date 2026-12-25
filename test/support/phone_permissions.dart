import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';

/// Stands in for the phone's own permission questions.
class PhonePermissions {
  PhonePermissions() {
    const channel = MethodChannel('flutter.baseflow.com/permissions/methods');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'checkPermissionStatus':
          return _status(call.arguments as int).index;
        case 'requestPermissions':
          final ids = (call.arguments as List).cast<int>();
          asked.addAll(ids.map(Permission.byValue));
          for (final id in ids) {
            final answer = answers[Permission.byValue(id)];
            if (answer != null) states[Permission.byValue(id)] = answer;
          }
          return {for (final id in ids) id: _status(id).index};
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  /// What the user already decided. Denied when it is missing.
  final states = <Permission, PermissionStatus>{};

  /// What the user answers when the phone asks.
  final answers = <Permission, PermissionStatus>{};

  /// Every question the phone showed.
  final asked = <Permission>[];

  PermissionStatus _status(int id) =>
      states[Permission.byValue(id)] ?? PermissionStatus.denied;
}
