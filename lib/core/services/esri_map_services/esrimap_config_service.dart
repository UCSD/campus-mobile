/// ============================================================================
/// File: esrimap_config_service.dart
/// Description: Service singleton fetching and caching backend EsriMapConfig
///              JSON data and authentication token endpoints, with offline
///              asset bundle fallback logic.
/// ============================================================================

import 'dart:convert';
import 'dart:async';

import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_config.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_runtime_controls.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Service managing remote map configuration loading and token URL lookup.
class EsriMapConfigService extends ChangeNotifier {
  /// Singleton instance accessor.
  static final EsriMapConfigService instance = EsriMapConfigService._();
  EsriMapConfigService._();

  /// Creates an isolated cache for tests while retaining the production fetch path.
  @visibleForTesting
  EsriMapConfigService.forTesting();

  /// Base API endpoint URL.
  static const String BASE_URL = 'https://appzxi70zi.execute-api.us-west-2.amazonaws.com/test/ArcGIS-Map';

  /// Asset bundle path for offline fallback map configuration JSON.
  static const String ASSET_FALLBACK_PATH = 'assets/esri_map_assets/mapConfig.json';

  EsriMapConfig? _config;
  Future<EsriMapConfig>? _pending;
  Future<void>? _controlsPending;
  Future<void>? _remotePending;
  bool _hasPersistedControls = false;
  int _controlsRevision = 0;
  EsriMapRuntimeControls _controls = const EsriMapRuntimeControls();
  static const _CONTROLS_CACHE_KEY = 'esri_map_runtime_controls';

  EsriMapRuntimeControls get runtimeControls => _controls;

  Future<void> loadRuntimeControls() => _controlsPending ??= _loadRuntimeControls();

  Future<void> _loadRuntimeControls() async {
    final revision = _controlsRevision;
    try {
      final preferences = await SharedPreferences.getInstance().timeout(const Duration(seconds: 2));
      if (revision != _controlsRevision) return;
      final cached = preferences.getString(_CONTROLS_CACHE_KEY);
      if (cached == null) return;
      _controls = EsriMapRuntimeControls.fromJson(jsonDecode(cached) as Map<String, dynamic>);
      _hasPersistedControls = true;
    } catch (error) {
      debugPrint('Map controls cache unavailable: $error');
    }
  }

  Future<void> refreshRemoteControls() {
    final pending = _remotePending;
    if (pending != null) return pending;
    final attempt = Completer<void>();
    _remotePending = attempt.future;
    _fetchRemoteAndUpdateCache().whenComplete(() {
      _remotePending = null;
      attempt.complete();
    });
    return attempt.future;
  }

  /// Fetches [EsriMapConfig], reusing existing or in-flight Future tasks.
  Future<EsriMapConfig> fetch() {
    _pending ??= _doFetch();
    return _pending!;
  }

  /// Returns cached [EsriMapConfig], or null if not yet loaded.
  EsriMapConfig? get cached => _config;

  /// Returns backend tokens URL for authentication challenge handlers.
  String get tokensUrl => '$BASE_URL/tokens';

  /// Fetches map configuration over network, falling back to local asset bundle if offline or failed.
  Future<EsriMapConfig> _doFetch() async {
    // 1. Instantly load local configuration JSON from app asset bundle so map opens immediately
    try {
      final fallbackJson = await rootBundle.loadString(ASSET_FALLBACK_PATH);
      _config = EsriMapConfig.fromJson(jsonDecode(fallbackJson) as Map<String, dynamic>);
      if (!_hasPersistedControls) _controls = _config!.features.mapControls;
    } catch (_) {
      // loadString caches failed reads and invalid JSON as well as successful assets.
      rootBundle.evict(ASSET_FALLBACK_PATH);
      _pending = null;
      rethrow;
    }

    // 2. Fire background network fetch to seamlessly update the cache for later
    unawaited(refreshRemoteControls());

    return _config!;
  }

  /// Silently fetches configuration over network in the background to update the cache.
  Future<void> _fetchRemoteAndUpdateCache() async {
    try {
      final response = await http.get(Uri.parse('$BASE_URL/config')).timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return;
      final config = EsriMapConfig.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
      _config = config;
      _pending = Future.value(config);
      _controls = config.features.mapControls;
      _controlsRevision++;
      _hasPersistedControls = true;
      notifyListeners();
      final preferences = await SharedPreferences.getInstance().timeout(const Duration(seconds: 2));
      await preferences.setString(_CONTROLS_CACHE_KEY, jsonEncode(_controls.toJson()));
    } catch (e) {
      debugPrint('Background remote map config fetch failed: $e');
    }
  }
}
