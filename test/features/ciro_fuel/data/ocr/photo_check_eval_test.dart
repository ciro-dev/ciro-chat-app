import 'dart:convert';
import 'dart:io';

import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_snapshot.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/photo_check.dart';
import 'package:flutter_test/flutter_test.dart';

/// Photo check evaluation (T329, SC-018). Reads lab exports (T323) anywhere
/// under `fixtures/eval/`, one folder per frame:
///
/// ```text
/// <name>/frame_luma.png     the raw luma plane, lossless
/// <name>/photo_check.json   {"crop": {l, t, r, b}, "result": {...}}
/// <name>/expected.json      {"recaptured": true | false, ...}
/// ```
///
/// Prints the catch rate (photos of screens found) and the false-alarm rate
/// (real frames taken for photos). With the full set (T324: at least 100
/// photos of screens and 200 real frames) it applies the gate: at least 90 %
/// caught and at most 2 % false alarms, or `kFuelPhotoCheck` ships off
/// (R47). Skipped while the folder holds no samples.
void main() {
  final root = Directory('test/features/ciro_fuel/data/ocr/fixtures/eval');
  final samples = root.existsSync()
      ? (root
            .listSync(recursive: true)
            .whereType<Directory>()
            .where(
              (d) =>
                  File('${d.path}/frame_luma.png').existsSync() &&
                  File('${d.path}/photo_check.json').existsSync() &&
                  File('${d.path}/expected.json').existsSync(),
            )
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path)))
      : <Directory>[];

  Map<String, dynamic> json(Directory d, String name) =>
      jsonDecode(File('${d.path}/$name').readAsStringSync())
          as Map<String, dynamic>;

  test('lab set: catch rate and false-alarm rate (SC-018)', () {
    var screens = 0, caught = 0, real = 0, falseAlarms = 0;
    final misses = <String>[];
    final alarms = <String>[];
    for (final d in samples) {
      final label = json(d, 'expected.json')['recaptured'];
      if (label is! bool) continue;
      final crop = IntRect.fromJson(
        json(d, 'photo_check.json')['crop'] as Map<String, dynamic>,
      );
      final luma = LumaPlane.fromPng(
        File('${d.path}/frame_luma.png').readAsBytesSync(),
      );
      final r = PhotoCheck.inspect(luma, crop);
      final name = d.path.split(Platform.pathSeparator).last;
      if (label) {
        screens++;
        if (r.suspected) {
          caught++;
        } else {
          misses.add('$name $r');
        }
      } else {
        real++;
        if (r.suspected) {
          falseAlarms++;
          alarms.add('$name $r');
        }
      }
    }
    final catchRate = screens == 0 ? 0.0 : caught / screens;
    final alarmRate = real == 0 ? 0.0 : falseAlarms / real;
    // ignore: avoid_print
    print(
      'photo check: caught $caught/$screens '
      '(${(catchRate * 100).toStringAsFixed(1)} %), false alarms '
      '$falseAlarms/$real (${(alarmRate * 100).toStringAsFixed(1)} %)',
    );
    for (final m in misses) {
      // ignore: avoid_print
      print('  missed: $m');
    }
    for (final a in alarms) {
      // ignore: avoid_print
      print('  false alarm: $a');
    }
    if (screens >= 100 && real >= 200) {
      expect(catchRate, greaterThanOrEqualTo(0.9), reason: 'SC-018 catch');
      expect(alarmRate, lessThanOrEqualTo(0.02), reason: 'SC-018 alarms');
    }
  }, skip: samples.isEmpty ? 'no lab exports with frame_luma.png yet' : false);
}
