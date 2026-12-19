import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

enum ApiRefreshFeature { events, shuttle, parking, dining, classes, studentId, staffId }

/// Default API refresh limits plus optional overrides loaded from remote config.
class ApiRefreshPolicy {
  ApiRefreshPolicy._();

  static final ApiRefreshPolicy instance = ApiRefreshPolicy._();

  @visibleForTesting
  ApiRefreshPolicy.forTesting();

  static const String endpointKey = 'API_REFRESH_CONFIG_ENDPOINT';

  static const Map<ApiRefreshFeature, Duration> defaults = {
    ApiRefreshFeature.events: Duration(minutes: 5),
    ApiRefreshFeature.shuttle: Duration(minutes: 1),
    ApiRefreshFeature.parking: Duration(minutes: 1),
    ApiRefreshFeature.dining: Duration(minutes: 10),
    ApiRefreshFeature.classes: Duration(minutes: 30),
    ApiRefreshFeature.studentId: Duration(hours: 1),
    ApiRefreshFeature.staffId: Duration(hours: 1),
  };

  final Map<ApiRefreshFeature, Duration> _intervals = Map.of(defaults);

  Duration intervalFor(ApiRefreshFeature feature) => _intervals[feature]!;

  /// Applies positive minute overrides. Invalid or missing values keep defaults.
  void applyRemoteConfig(Map<String, dynamic> config) {
    for (final feature in ApiRefreshFeature.values) {
      final value = config[_remoteKey(feature)] ?? config[feature.name];
      final minutes = value is num ? value.toInt() : int.tryParse('${value ?? ''}');
      if (minutes != null && minutes > 0) _intervals[feature] = Duration(minutes: minutes);
    }
  }

  void resetToDefaults() {
    _intervals
      ..clear()
      ..addAll(defaults);
  }

  static String _remoteKey(ApiRefreshFeature feature) => switch (feature) {
    ApiRefreshFeature.studentId => 'student_id',
    ApiRefreshFeature.staffId => 'staff_id',
    _ => feature.name,
  };
}

/// Tracks the last request attempt for one feature and enforces its minimum interval.
class ApiRefreshGate {
  ApiRefreshGate(this._interval, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final Duration Function() _interval;
  final DateTime Function() _clock;
  DateTime? _lastAttempt;

  bool tryAcquire({bool force = false}) {
    final now = _clock();
    final lastAttempt = _lastAttempt;
    if (!force && lastAttempt != null && now.difference(lastAttempt) < _interval()) return false;
    _lastAttempt = now;
    return true;
  }

  void reset() => _lastAttempt = null;
}

/// Loads optional remote refresh-limit overrides without blocking startup.
class ApiRefreshConfigService {
  ApiRefreshConfigService({Dio? client, ApiRefreshPolicy? policy})
    : _client = client,
      _policy = policy ?? ApiRefreshPolicy.instance;

  final Dio? _client;
  final ApiRefreshPolicy _policy;

  Future<void> load() async {
    final endpoint = dotenv.env[ApiRefreshPolicy.endpointKey]?.trim();
    if (endpoint == null || endpoint.isEmpty) return;

    final client =
        _client ??
        Dio(BaseOptions(connectTimeout: const Duration(seconds: 5), receiveTimeout: const Duration(seconds: 5)));
    try {
      final response = await client.get<dynamic>(endpoint, options: Options(responseType: ResponseType.json));
      if (response.statusCode != 200 || response.data == null) return;
      final decoded = response.data is Map ? response.data : jsonDecode(response.data.toString());
      if (decoded is Map) _policy.applyRemoteConfig(Map<String, dynamic>.from(decoded));
    } catch (_) {
      // Built-in defaults stay active when remote configuration is unavailable.
    } finally {
      if (_client == null) client.close(force: true);
    }
  }
}
