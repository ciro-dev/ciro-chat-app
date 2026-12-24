import 'dart:async';
import 'dart:typed_data';

import 'package:injectable/injectable.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import '../../../../core/helpers/permission_service.dart';
import '../../domain/services/talk_audio.dart';

@Injectable(as: TalkRecorder)
class MicTalkRecorder implements TalkRecorder {
  /// Created by the first [start]: it opens a channel to the platform.
  AudioRecorder? _recorder;
  StreamSubscription<RecordState>? _states;
  final _interruptions = StreamController<void>.broadcast();

  /// Completes when the current recording has delivered its last piece.
  Completer<void>? _delivered;

  @override
  Stream<void> get interruptions => _interruptions.stream;

  @override
  Future<bool> isAllowed() => Permission.microphone.isGranted;

  @override
  Future<bool> askPermission() =>
      PermissionService.requestSingle(Permission.microphone);

  @override
  Future<Stream<Uint8List>> start() async {
    final recorder = _recorder ??= AudioRecorder();
    // The recorder pauses itself when a phone call takes the microphone.
    _states ??= recorder.onStateChanged().listen((state) {
      if (state == RecordState.pause) _interruptions.add(null);
    });
    final recording = await recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
      ),
    );
    final delivered = _delivered = Completer<void>();
    return recording.transform(
      StreamTransformer.fromHandlers(
        handleDone: (sink) {
          sink.close();
          if (!delivered.isCompleted) delivered.complete();
        },
      ),
    );
  }

  @override
  Future<void> stop() async {
    await _recorder?.stop();
    // The last piece can come after the recorder says it has stopped.
    await _delivered?.future.timeout(
      const Duration(seconds: 1),
      onTimeout: () {},
    );
    _delivered = null;
  }

  @override
  Future<void> dispose() async {
    await _states?.cancel();
    await _interruptions.close();
    await _recorder?.dispose();
  }
}
