import 'dart:io';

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
/// only plays smoothly once fully cached. The `scale`/CRF settings additionally
/// cap resolution and bitrate so a heavy source doesn't outrun the player's
/// buffer on the first pass.
class ReelVideoExport {
  ReelVideoExport._();

  /// libx264/aac re-encode settings.
  static const String encodeArgs =
      '-c:v libx264 -preset veryfast -crf 28 -pix_fmt yuv420p '
      '-c:a aac -b:a 128k -movflags +faststart';

  /// Downscale to ≤720px wide, preserving aspect ratio (`-2` keeps the height
  /// even, as the yuv420p pixel format requires).
  static const String scaleFilter = "scale='min(720,iw)':-2";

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
