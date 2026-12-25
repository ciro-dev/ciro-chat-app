import 'dart:async';

import 'package:ciro_chat_app/core/utils/release_logging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DebugPrintCallback original;
  setUp(() => original = debugPrint);
  tearDown(() => debugPrint = original);

  test('a release build writes nothing to the phone log', () async {
    final printed = <String>[];

    await runZoned(
      () async {
        silenceLogsInRelease(release: true);
        debugPrint('[CALL] token=secret');
        await Future<void>.delayed(Duration.zero);
      },
      zoneSpecification: ZoneSpecification(
        print: (_, _, _, line) => printed.add(line),
      ),
    );

    expect(printed, isEmpty);
  });

  test('other builds keep their log', () {
    silenceLogsInRelease(release: false);

    expect(debugPrint, same(original));
  });
}
