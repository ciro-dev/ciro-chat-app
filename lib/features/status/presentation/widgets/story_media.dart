import 'dart:async';
import 'dart:io';

import 'package:ciro_chat_app/core/utils/url_utils.dart';
import 'package:ciro_chat_app/features/status/domain/entities/status_content_type.dart';
import 'package:ciro_chat_app/features/status/domain/entities/status_entity.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:video_player/video_player.dart';

/// Without an answer from the server the status counts as failed, so that it
/// never stops the ones after it.
const _kLoadLimit = Duration(seconds: 20);

/// Plays the video or the voice recording of one status, from the server or,
/// before the upload is done, from this phone.
class StoryMedia extends ChangeNotifier {
  StoryMedia(this._status);

  final StatusEntity _status;
  VideoPlayerController? _video;
  AudioPlayer? _audio;
  final List<StreamSubscription<void>> _subscriptions = [];
  bool _wantsToPlay = false;
  bool _disposed = false;

  /// The loaded video, null for a voice recording.
  VideoPlayerController? get video => isReady ? _video : null;

  bool get isReady => _isReady;
  bool _isReady = false;

  bool get hasFailed => _hasFailed;
  bool _hasFailed = false;

  /// How much was played, from 0 to 1. It is 1 only at the end.
  double get progress => _progress;
  double _progress = 0;

  Future<void> load() async {
    try {
      final isVideo = _status.contentType == StatusContentType.video;
      await (isVideo ? _loadVideo() : _loadVoice()).timeout(_kLoadLimit);
      if (_disposed || _hasFailed) return;
      _isReady = true;
      _apply();
      notifyListeners();
    } catch (e) {
      _fail(e);
    }
  }

  Future<void> _loadVideo() async {
    final file = _localFile;
    final url = _url;
    final video = file != null
        ? VideoPlayerController.file(file)
        : VideoPlayerController.networkUrl(
            Uri.parse(url),
            httpHeaders: UrlUtils.authHeadersFor(url) ?? const {},
          );
    _video = video;
    await video.initialize();
    if (_disposed) return;
    video.addListener(() {
      final value = video.value;
      if (value.hasError) return _fail(value.errorDescription);
      _report(value.position, value.duration, ended: value.isCompleted);
    });
  }

  Future<void> _loadVoice() async {
    final file = _localFile;
    final url = _url;
    // The proxy of just_audio would need plain HTTP inside the phone.
    final audio = AudioPlayer(useProxyForRequestHeaders: false);
    _audio = audio;
    await audio.setAudioSource(
      file != null
          ? AudioSource.file(file.path)
          : AudioSource.uri(
              Uri.parse(url),
              headers: UrlUtils.authHeadersFor(url),
            ),
    );
    if (_disposed) return;
    _subscriptions
      ..add(
        audio.positionStream.listen(
          (position) => _report(position, audio.duration, ended: false),
        ),
      )
      ..add(
        audio.processingStateStream.listen((state) {
          if (state == ProcessingState.completed) {
            _report(Duration.zero, null, ended: true);
          }
        }),
      )
      ..add(audio.errorStream.listen(_fail));
  }

  File? get _localFile {
    final path = _status.mediaUrl ?? '';
    if (path.isEmpty || path.startsWith('http')) return null;
    final file = File(path);
    return file.existsSync() ? file : null;
  }

  String get _url => UrlUtils.resolveMediaUrl(_status.mediaUrl);

  void _report(Duration position, Duration? length, {required bool ended}) {
    if (_disposed || _hasFailed || _progress == 1) return;
    if (ended) {
      _progress = 1;
    } else if (length != null && length > Duration.zero) {
      // The player says when it is over, the position can be there too early.
      _progress = (position.inMilliseconds / length.inMilliseconds).clamp(
        0,
        0.999,
      );
    }
    notifyListeners();
  }

  void _fail(Object? error) {
    if (_disposed || _hasFailed) return;
    debugPrint('[StoryMedia] ${_status.id} cannot be played: $error');
    _hasFailed = true;
    _isReady = false;
    _progress = 0;
    _video?.pause();
    _audio?.pause();
    notifyListeners();
  }

  void play() {
    _wantsToPlay = true;
    _apply();
  }

  void pause() {
    _wantsToPlay = false;
    _apply();
  }

  /// A player that is still loading starts when it is ready, if nothing
  /// stopped it in the meantime.
  void _apply() {
    if (!_isReady || _progress == 1) return;
    if (_wantsToPlay) {
      _video?.play();
      _audio?.play();
    } else {
      _video?.pause();
      _audio?.pause();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _video?.dispose();
    _audio?.dispose();
    super.dispose();
  }
}

/// Shows [media]: the video, or a microphone for a voice recording.
class StoryMediaView extends StatelessWidget {
  const StoryMediaView({super.key, required this.media});

  final StoryMedia media;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: media,
      builder: (context, _) {
        if (media.hasFailed) {
          return Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'status_create.play_failed'.tr(),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 18),
            ),
          );
        }
        if (!media.isReady) {
          return const CircularProgressIndicator(color: Colors.white54);
        }
        if (media.video case final video?) {
          return AspectRatio(
            aspectRatio: video.value.aspectRatio,
            child: VideoPlayer(video),
          );
        }
        return const Icon(Icons.mic, size: 100, color: Colors.white);
      },
    );
  }
}
