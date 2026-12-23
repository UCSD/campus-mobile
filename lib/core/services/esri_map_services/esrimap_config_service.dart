/// ============================================================================
/// File: esrimap_config_service.dart
/// Description: Service singleton loading and caching bundled EsriMapConfig
///              JSON data and exposing the authentication token endpoint.
/// ============================================================================

import 'dart:convert';

import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_config.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_runtime_controls.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

/// Service managing bundled map configuration loading and token URL lookup.
class EsriMapConfigService extends ChangeNotifier {
  /// Singleton instance accessor.
  static final EsriMapConfigService instance = EsriMapConfigService._();
  EsriMapConfigService._();

  /// Creates an isolated cache for tests while retaining the production fetch path.
  @visibleForTesting
  EsriMapConfigService.forTesting();

  /// Base API endpoint URL.
  static const String BASE_URL = 'https://appzxi70zi.execute-api.us-west-2.amazonaws.com/test/ArcGIS-Map';

  /// Bundled map configuration asset (the sole source of map configuration).
  static const String ASSET_FALLBACK_PATH = 'assets/esri_map_assets/mapConfig.json';

  EsriMapConfig? _config;
  Future<EsriMapConfig>? _pending;
  Future<void>? _controlsPending;
  bool _hasPersistedControls = false;
  EsriMapRuntimeControls _controls = const EsriMapRuntimeControls();
  static const _CONTROLS_CACHE_KEY = 'esri_map_runtime_controls';

  EsriMapRuntimeControls get runtimeControls => _controls;

  Future<void> loadRuntimeControls() => _controlsPending ??= _loadRuntimeControls();

  Future<void> _loadRuntimeControls() async {
    try {
      final preferences = await SharedPreferences.getInstance().timeout(const Duration(seconds: 2));
      final cached = preferences.getString(_CONTROLS_CACHE_KEY);
      if (cached == null) return;
      _controls = EsriMapRuntimeControls.fromJson(jsonDecode(cached) as Map<String, dynamic>);
      _hasPersistedControls = true;
    } catch (error) {
      debugPrint('Map controls cache unavailable: $error');
    }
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

  /// Loads map configuration from the bundled asset.
  Future<EsriMapConfig> _doFetch() async {
    // Load the bundled configuration JSON so the map opens immediately.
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

    return _config!;
  }
}
