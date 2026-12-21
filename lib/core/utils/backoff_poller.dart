import 'dart:async';

/// Polls with growing gaps (2, 2, 3, 5, 8 s, then 8 s for good), so a status
/// change shows within 10 s (research R21, SC-009). [poll] returns `true`
/// when the result is final; the poller then stops. [pause] stops the ticks
/// while the app is in the background and [resume] polls at once.
class BackoffPoller {
  BackoffPoller({
    required Future<bool> Function() poll,
    List<Duration> delays = defaultDelays,
  }) : _poll = poll,
       _delays = delays;

  static const List<Duration> defaultDelays = [
    Duration(seconds: 2),
    Duration(seconds: 2),
    Duration(seconds: 3),
    Duration(seconds: 5),
    Duration(seconds: 8),
  ];

  final Future<bool> Function() _poll;
  final List<Duration> _delays;

  Timer? _timer;
  int _attempt = 0;
  bool _running = false;
  bool _paused = false;
  bool _inFlight = false;
  bool _disposed = false;

  bool get isRunning => _running && !_paused;

  void start() {
    if (_disposed) return;
    _running = true;
    _paused = false;
    _attempt = 0;
    _schedule();
  }

  void pause() {
    _paused = true;
    _timer?.cancel();
    _timer = null;
  }

  void resume() {
    if (_disposed || !_running || !_paused) return;
    _paused = false;
    _timer?.cancel();
    _tick();
  }

  void stop() {
    _running = false;
    _timer?.cancel();
    _timer = null;
  }

  void dispose() {
    _disposed = true;
    stop();
  }

  Duration get _nextDelay =>
      _delays[_attempt < _delays.length ? _attempt : _delays.length - 1];

  void _schedule() {
    _timer?.cancel();
    if (!_running || _paused || _disposed) return;
    _timer = Timer(_nextDelay, _tick);
  }

  Future<void> _tick() async {
    if (!_running || _paused || _disposed || _inFlight) return;
    _inFlight = true;
    bool done = false;
    try {
      done = await _poll();
    } catch (_) {
      done = false;
    } finally {
      _inFlight = false;
    }
    if (_disposed) return;
    if (done) {
      stop();
      return;
    }
    _attempt++;
    _schedule();
  }
}
