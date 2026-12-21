import 'dart:convert';
import 'dart:io';

import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_snapshot.dart';

class OcrFixture {
  OcrFixture(this.name, this.source, this.snapshot, this.expected);

  final String name;
  final String source;
  final OcrSnapshot snapshot;

  /// `null` means "must not produce a candidate".
  final Map<String, dynamic>? expected;
}

/// Reads every `*.json` under `fixtures/<kind>/`, sorted by file name.
List<OcrFixture> loadOcrFixtures(String kind) {
  final dir = Directory('test/features/ciro_fuel/data/ocr/fixtures/$kind');
  if (!dir.existsSync()) return const [];
  final files =
      dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  return [
    for (final f in files)
      () {
        final json = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
        final lines = [
          for (final l in json['lines'] as List<dynamic>)
            OcrLine(
              (l as Map<String, dynamic>)['text'] as String,
              IntRect.fromJson(l['box'] as Map<String, dynamic>),
            ),
        ];
        return OcrFixture(
          f.uri.pathSegments.last.replaceAll('.json', ''),
          json['source'] as String? ?? '',
          OcrSnapshot(lines),
          json['expected'] as Map<String, dynamic>?,
        );
      }(),
  ];
}
