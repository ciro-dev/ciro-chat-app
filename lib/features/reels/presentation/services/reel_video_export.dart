import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_min/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min/ffmpeg_session.dart';
import 'package:ffmpeg_kit_flutter_new_min/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// ffmpeg export settings for reel uploads. Every video passes
/// [ReelTrimmerScreen], also one that is short enough, so every uploaded reel
/// has the same format and is never too long for the server.
///
/// The critical flag is `-movflags +faststart`, which relocates the MP4 `moov`
/// atom to the front of the file. Without it, a progressively-downloaded clip
/// whose `moov` sits at the end stutters badly on the first playback (the
/// player can't begin decoding until it has fetched the tail of the file) and
/// only plays smoothly once fully cached. The scale and the bitrate additionally
/// cap resolution and bitrate so a heavy source doesn't outrun the player's
/// buffer on the first pass.
class ReelVideoExport {
  ReelVideoExport._();

  /// H.264 from the encoder of the phone, and AAC. libx264 is GPL, which a
  /// closed app cannot use, so the app has an ffmpeg build without it.
  ///
  /// - These encoders have no CRF. 3 Mbit/s is about 23 MB for 59 seconds.
  /// - `nv12`: some Android encoders refuse `yuv420p`.
  /// - `-g`: MediaCodec wants at least one second of frames between two key
  ///   frames, also at 60 frames per second.
  /// - `-allow_sw`: iOS uses its own software encoder if the other is busy.
  static String get encodeArgs {
    final encoder = defaultTargetPlatform == TargetPlatform.iOS
        ? 'h264_videotoolbox -allow_sw 1'
        : 'h264_mediacodec';
    return '-c:v $encoder -b:v 3M -g 60 -pix_fmt nv12 '
        '-c:a aac -b:a 128k -movflags +faststart';
  }

  /// Downscale to ≤720px wide, preserving aspect ratio (`-2` keeps the height
  /// even, as the nv12 pixel format requires).
  static const String scaleFilter = "scale='min(720,iw)':-2";

  /// Cuts [duration] from [start] out of [input]. Both paths are quoted.
  static String trimCommand({
    required Duration start,
    required Duration duration,
    required List<String> filters,
    required String input,
    required String output,
  }) {
    final vf = '-vf "${[...filters, scaleFilter].join(',')}"';
    return '-ss $start -i $input -t $duration $vf $encodeArgs -y $output';
  }

  /// Runs [command] and throws if it fails or is stuck. [onStarted] gets the
  /// session, so that the caller can cancel it.
  static Future<void> run(
    String command, {
    ValueChanged<FFmpegSession>? onStarted,
  }) async {
    final frames = StreamController<int>();
    final finished = Completer<FFmpegSession>();
    final session = await FFmpegKit.executeAsync(
      command,
      finished.complete,
      null,
      (statistics) => frames.add(statistics.getVideoFrameNumber()),
    );
    onStarted?.call(session);
    try {
      await untilStuck(finished.future, frames.stream);
    } on TimeoutException {
      unawaited(FFmpegKit.cancel(session.getSessionId()));
      rethrow;
    }
    final code = await session.getReturnCode();
    if (ReturnCode.isSuccess(code)) return;
    debugPrint(
      '[ReelVideoExport] ffmpeg FAILED (code=$code):\n'
      '${await session.getAllLogsAsString()}',
    );
    throw Exception('ffmpeg failed');
  }

  /// The result of [work], or a [TimeoutException] when the number in [frames]
  /// does not grow for [limit]. The encoder of a phone can stop to answer, but
  /// a slow phone with a long video needs its time.
  @visibleForTesting
  static Future<T> untilStuck<T>(
    Future<T> work,
    Stream<int> frames, {
    Duration limit = const Duration(seconds: 30),
  }) async {
    final stuck = Completer<T>();
    Timer startTimer() => Timer(
      limit,
      () => stuck.completeError(TimeoutException('ffmpeg is stuck', limit)),
    );
    var timer = startTimer();
    var last = 0;
    final subscription = frames.listen((frame) {
      if (frame <= last) return;
      last = frame;
      timer.cancel();
      timer = startTimer();
    });
    try {
      return await Future.any([work, stuck.future]);
    } finally {
      timer.cancel();
      unawaited(subscription.cancel());
    }
  }

  static Future<Directory> _reelsTmpDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/reels_tmp');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// v5 (R22): `video_editor` 3.0.0 runs `Uri.encodeFull(path)` on iOS when
  /// it builds its internal `VideoPlayerController`, so any space or special
  /// char in a recorded/picked filename (e.g. "Screen Recording ….mov")
  /// becomes `%20` and the player fails to load a now-nonexistent path
  /// (OSStatus -17913). Every capture/pick is copied to a space-free name
  /// under `<appDocs>/reels_tmp/` before the trimmer ever opens (FR-081) —
  /// [purgeReelsTmp] clears the directory on every flow exit.
  static Future<File> copyToSafePath(File source) async {
    final dir = await _reelsTmpDir();
    final lastDot = source.path.lastIndexOf('.');
    final ext = lastDot != -1 ? source.path.substring(lastDot + 1) : 'mp4';
    final dest = '${dir.path}/${const Uuid().v4()}.$ext';
    return source.copy(dest);
  }

  /// Clears `reels_tmp` — called when the creation flow exits via a
  /// successful post, a back-out discard, or abandonment, so temp copies
  /// never accumulate (FR-081, binding rule 14).
  static Future<void> purgeReelsTmp() async {
    try {
      final dir = await _reelsTmpDir();
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (e) {
      debugPrint('[ReelVideoExport] purgeReelsTmp failed: $e');
    }
  }
}
