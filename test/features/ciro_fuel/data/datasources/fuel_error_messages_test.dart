import 'dart:io';

import 'package:ciro_chat_app/features/ciro_fuel/data/datasources/fuel_error_messages.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fails when the backend changes a message the app matches on (until B-09).
void main() {
  final dir = Directory('../ciro-app-backend-local/src/modules/ciro-fuel');
  final skip = !dir.existsSync() ? 'backend folder not found' : false;

  test('every message constant appears in the backend source', () {
    final source = dir
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.ts') && !f.path.endsWith('.spec.ts'))
        .map((f) => f.readAsStringSync())
        .join('\n');
    final extra = Directory('../ciro-app-backend-local/src/common');
    final common = extra.existsSync()
        ? extra
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.ts'))
              .map((f) => f.readAsStringSync())
              .join('\n')
        : '';
    final all = '$source\n$common';
    final missing = FuelErrorMessages.all
        .where((m) => !all.contains(m))
        .toList();
    expect(missing, isEmpty);
  }, skip: skip);
}
