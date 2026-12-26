import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:ciro_chat_app/core/utils/url_utils.dart';
import '../../domain/entities/message.dart';

/// The path of the voice note of [message] on this device. Downloads it when
/// it is not here yet. Null while the message has no audio, during its upload.
///
/// Never give a web address to `PlayerController`: on iOS 27 it stops the whole
/// app, and no `catch` in Dart can prevent that.
///
/// Throws when the download fails.
Future<String?> voiceNoteFile(
  Message message, {
  BaseCacheManager? cache,
}) async {
  final localPath = message.metadata?['localPath'] as String?;
  if (localPath != null && File(localPath).existsSync()) return localPath;

  final url = message.resolvedFileUrl;
  if (url.isEmpty) return null;
  final file = await (cache ?? DefaultCacheManager())
      .getSingleFile(url, headers: UrlUtils.authHeadersFor(url) ?? const {})
      .timeout(const Duration(seconds: 60));
  return file.path;
}
