import 'dart:typed_data';

/// The microphone.
abstract class TalkRecorder {
  Future<bool> isAllowed();

  /// Opens the system's question. The answer is `false` when the user refused
  /// for good, because the system does not ask again.
  Future<bool> askPermission();

  /// Records 16-bit mono PCM at 16 kHz, in pieces of any size. The stream
  /// closes after [stop] has delivered the last piece.
  Future<Stream<Uint8List>> start();

  Future<void> stop();

  /// Something else took the microphone, such as a phone call.
  Stream<void> get interruptions;

  Future<void> dispose();
}

/// The speaker.
abstract class TalkPlayer {
  /// Plays 16-bit mono PCM at 24 kHz while it is still arriving. Completes
  /// when [audio] has closed and all of it was heard, or after [stop].
  Future<void> play(Stream<Uint8List> audio);

  Future<void> stop();

  Future<void> dispose();
}
