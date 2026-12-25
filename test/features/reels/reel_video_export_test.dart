import 'dart:async';

import 'package:ciro_chat_app/features/reels/presentation/services/reel_video_export.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  String command() => ReelVideoExport.trimCommand(
    start: const Duration(seconds: 3),
    duration: const Duration(seconds: 59),
    filters: const ['transpose=1'],
    input: "'/tmp/in.mp4'",
    output: "'/tmp/out.mp4'",
  );

  test('Android encodes with MediaCodec', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(
      command(),
      "-ss 0:00:03.000000 -i '/tmp/in.mp4' -t 0:00:59.000000 "
      "-vf \"transpose=1,scale='min(720,iw)':-2\" "
      '-c:v h264_mediacodec -b:v 3M -g 60 -pix_fmt nv12 '
      "-c:a aac -b:a 128k -movflags +faststart -y '/tmp/out.mp4'",
    );
  });

  test('iPhone encodes with VideoToolbox', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(command(), contains('-c:v h264_videotoolbox -allow_sw 1 -b:v 3M '));
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test('no option of the GPL encoder is left ($platform)', () {
      debugDefaultTargetPlatformOverride = platform;
      for (final option in ['libx264', '-crf', '-preset']) {
        expect(command(), isNot(contains(option)));
      }
    });
  }

  group('untilStuck', () {
    const limit = Duration(seconds: 30);

    test('gives up when no new frame comes', () {
      fakeAsync((async) {
        final frames = StreamController<int>();
        Object? error;
        ReelVideoExport.untilStuck(
          Completer<void>().future,
          frames.stream,
        ).catchError((Object e) => error = e);
        // ffmpeg keeps reporting, but always the same frame.
        for (var i = 0; i < 29; i++) {
          frames.add(0);
          async.elapse(const Duration(seconds: 1));
        }
        expect(error, isNull);
        async.elapse(const Duration(seconds: 1));
        expect(error, isA<TimeoutException>());
      });
    });

    test('a slow export that goes on is not stopped', () {
      fakeAsync((async) {
        final frames = StreamController<int>();
        final work = Completer<String>();
        String? result;
        ReelVideoExport.untilStuck(
          work.future,
          frames.stream,
        ).then((r) => result = r);
        for (var i = 1; i <= 20; i++) {
          frames.add(i);
          async.elapse(limit - const Duration(seconds: 1));
        }
        work.complete('done');
        async.flushMicrotasks();
        expect(result, 'done');
        expect(async.pendingTimers, isEmpty);
      });
    });
  });
}
