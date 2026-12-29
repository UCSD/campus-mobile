import 'dart:async';

/// Retries an optional map resource without interrupting its working fallback.
class EsriMapResourceRetry {
  EsriMapResourceRetry({required this.isActive, required this.load});

  final bool Function() isActive;
  final Future<bool> Function() load;
  static const _delays = [5, 10, 20, 30];
  Timer? _timer;
  bool _loading = false;
  bool _paused = false;
  bool _disposed = false;
  int _failures = 0;

  Future<void> retryNow() async {
    if (_disposed) return;
    if (!isActive()) {
      pause();
      return;
    }
    _paused = false;
    if (_loading) return;
    _timer?.cancel();
    _timer = null;
    _loading = true;
    var ready = false;
    try {
      ready = await load();
    } catch (_) {
      // The fallback stays usable even when a resource throws during recovery.
    } finally {
      _loading = false;
      if (!_disposed) {
        if (ready) {
          _failures = 0;
        } else if (!_paused && isActive()) {
          final index = _failures < _delays.length ? _failures : _delays.length - 1;
          _failures++;
          _timer = Timer(Duration(seconds: _delays[index]), () => unawaited(retryNow()));
        }
      }
    }
  }

  void pause() {
    _paused = true;
    _timer?.cancel();
    _timer = null;
    _failures = 0;
  }

  void dispose() {
    _disposed = true;
    pause();
  }
}
