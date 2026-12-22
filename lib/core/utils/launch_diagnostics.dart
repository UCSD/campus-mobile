import 'package:flutter/foundation.dart';

/// Device-console milestones remain available before Firebase initializes.
class LaunchDiagnostics {
  static final _clock = Stopwatch()..start();

  static void mark(String stage) => debugPrint('[launch ${_clock.elapsedMilliseconds}ms] $stage');
}
