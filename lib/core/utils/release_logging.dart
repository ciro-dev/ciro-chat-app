import 'package:flutter/foundation.dart';

/// `debugPrint` also writes to the phone's log in a release build, and that
/// log can be read with a cable or from a bug report. The app's log lines name
/// chats, files and errors, so a release build prints none of them.
///
/// Must be the first call of every entry point: each isolate has its own
/// `debugPrint`.
void silenceLogsInRelease({bool release = kReleaseMode}) {
  if (release) debugPrint = (String? message, {int? wrapWidth}) {};
}
