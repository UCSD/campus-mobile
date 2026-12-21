import 'dart:async';

/// Writes the first position promptly, then coalesces updates without overlapping writes.
class EsriMapLocationCacheWriter {
  EsriMapLocationCacheWriter({required this.write, this.onError, this.interval = const Duration(seconds: 2)});

  final Future<void> Function(double latitude, double longitude) write;
  final void Function(Object error)? onError;
  final Duration interval;
  (double, double)? _pending;
  Timer? _timer;
  bool _writing = false;
  bool _disposed = false;

  void add(double latitude, double longitude) {
    if (_disposed || !latitude.isFinite || !longitude.isFinite) return;
    _pending = (latitude, longitude);
    if (_timer == null && !_writing) unawaited(_flush());
  }

  Future<void> _flush() async {
    if (_disposed || _writing || _pending == null) return;
    final position = _pending!;
    _pending = null;
    _writing = true;
    _timer = Timer(interval, () {
      _timer = null;
      unawaited(_flush());
    });
    try {
      await write(position.$1, position.$2);
    } catch (error) {
      onError?.call(error);
    } finally {
      _writing = false;
      if (!_disposed && _timer == null && _pending != null) unawaited(_flush());
    }
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _pending = null;
  }
}
