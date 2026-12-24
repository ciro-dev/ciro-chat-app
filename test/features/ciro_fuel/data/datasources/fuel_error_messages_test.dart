import 'dart:io';

import 'package:ciro_chat_app/features/ciro_fuel/data/datasources/fuel_error_messages.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fails when the backend changes a message the app matches on (until B-09).
void main() {
  const backend = '../ciro-app-backend-local/src';
  final skip = !Directory('$backend/modules/ciro-fuel').existsSync()
      ? 'backend folder not found'
      : false;

  String sourceOf(String path) {
    final dir = Directory(path);
    if (!dir.existsSync()) return '';
    return dir
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.ts') && !f.path.endsWith('.spec.ts'))
        .map((f) => f.readAsStringSync())
        .join('\n');
  }

  test('every message constant appears in the backend source', () {
    final source = [
      '$backend/modules/ciro-fuel',
      '$backend/modules/payments',
      '$backend/common',
    ].map(sourceOf).join('\n');
    final missing = FuelErrorMessages.all
        .where((m) => !source.contains(m))
        .toList();
    expect(missing, isEmpty);
  }, skip: skip);
}
