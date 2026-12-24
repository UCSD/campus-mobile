/// ============================================================================
/// File: esrimap.dart
/// Description: Main campus Esri map screen widget. Integrates the 2D/3D map view,
///              location display, top search bar, floating action buttons,
///              basemap & operational layer controls, and bottom slide-over panels.
/// ============================================================================

import 'dart:async';
import 'dart:convert' as galleryJson;
import 'package:campus_mobile_experimental/core/models/dining.dart' as galleryDining;
import 'package:campus_mobile_experimental/core/models/parking.dart' as galleryParking;
import 'package:campus_mobile_experimental/core/models/availability.dart' as galleryAvailability;
import 'dart:math' as math;

import 'package:arcgis_maps/arcgis_maps.dart';
import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_ai_search_model.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_basemaps.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_config.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_runtime_controls.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_search_category.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/map_search_result.dart';
import 'package:campus_mobile_experimental/core/providers/bottom_nav.dart';
import 'package:campus_mobile_experimental/core/services/esri_map_services/esrimap_auth_handler.dart';
import 'package:campus_mobile_experimental/core/services/esri_map_services/esrimap_basemap_factory.dart';
import 'package:campus_mobile_experimental/core/services/esri_map_services/esrimap_config_service.dart';
import 'package:campus_mobile_experimental/core/services/esri_map_services/esrimap_location_cache_writer.dart';
import 'package:campus_mobile_experimental/core/services/esri_map_services/esrimap_route_service.dart';
import 'package:campus_mobile_experimental/core/services/esri_map_services/esrimap_search_service.dart';
import 'package:campus_mobile_experimental/core/utils/esri_map_feature_flags.dart';
import 'package:campus_mobile_experimental/core/utils/launch_diagnostics.dart';
import 'package:campus_mobile_experimental/core/utils/esri_map_selection.dart';
import 'package:campus_mobile_experimental/ui/common/app_snack_bar.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_ai_search_sheet.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_category_list_panel.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_detail_slide_over.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_fab.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_layers_panel.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_scale_bar.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_scene.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_search_bar.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_suggestions_panel.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_viewport.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_lifecycle_host.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_viewpoint_display.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_fallback.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_callout_content.dart';
import 'package:campus_mobile_experimental/ui/esrimap/search_prefetch_cache.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:provider/provider.dart';
import 'package:campus_mobile_experimental/core/providers/dining.dart';
import 'package:campus_mobile_experimental/core/providers/parking.dart';
import 'package:campus_mobile_experimental/core/providers/availability.dart';
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hive/hive.dart';
import 'package:url_launcher/url_launcher.dart';

import 'dart:ui' as ui;

// Re-export MapSearchResult so callers importing esrimap.dart retain access
export 'package:campus_mobile_experimental/core/models/esri_map_models/map_search_result.dart'
    show MapSearchResult, MapSearchSource;

/// Builds the screen's map/scene slot with an injectable map child for layout tests.
Widget buildEsriMapViewport({
  required WidgetBuilder mapBuilder,
  required int sceneIndex,
  Widget? scene3D,
  Widget? sceneDrone,
  required void Function(PointerDownEvent) onPointerDown,
  required String? errorMessage,
  required VoidCallback onRetry,
  required bool isActiveTab,
  bool isMapAttached = true,
  bool isLoading = false,
  bool isRetryPending = false,
}) => Positioned.fill(
  child: Semantics(
    sortKey: const OrdinalSortKey(3.0),
    child: EsriMapViewport(
      mapBuilder: (context) => AbsorbPointer(
        absorbing: !isMapAttached || isLoading || errorMessage != null || isRetryPending,
        child: IndexedStack(
          index: sceneIndex,
          sizing: StackFit.expand,
          children: [
            Semantics(
              label: 'Interactive 2D Campus Map',
              hint: 'Double tap and hold, then drag to pan. Pinch to zoom.',
              child: Listener(onPointerDown: onPointerDown, child: mapBuilder(context)),
            ),
            Semantics(
              label: 'Interactive 3D Campus Scene',
              hint: 'Double tap and hold, then drag to pan. Pinch to zoom.',
              child: scene3D ?? const SizedBox.shrink(),
            ),
            Semantics(
              label: 'Interactive 3D Drone Scene',
              hint: 'Double tap and hold, then drag to pan. Pinch to zoom.',
              child: sceneDrone ?? const SizedBox.shrink(),
            ),
          ],
        ),
      ),
      isLoading: isLoading && isActiveTab && errorMessage == null,
      errorMessage: errorMessage,
      onRetry: onRetry,
      isRetryPending: isRetryPending,
      isActiveTab: isActiveTab,
    ),
  ),
);

/// Screen stack shared with SDK-free tests of the Scaffold's body constraints.
Widget buildEsriMapStack({required List<Widget> children}) => SizedBox.expand(
  // Reserve the full body while keeping non-positioned overlays loosely sized.
  // Expanding the empty disabled detail panel would absorb taps on Reload.
  child: Stack(children: children),
);

/// Shared wrapper for screen controls during startup feedback.
Widget buildEsriMapControls({required bool enabled, required Widget child}) => Semantics(
  enabled: enabled,
  child: ExcludeFocus(
    excluding: !enabled,
    child: AbsorbPointer(absorbing: !enabled, child: child),
  ),
);

/// Screen-owned initialization with injectable factories for SDK-free tests.
/// The native screen and the test probe execute the same construction methods.
mixin EsriMapInitialization<TMap, TBasemap> {
  late final TMap _map;
  final Map<BasemapType, TBasemap> _basemaps = {};
  Future<void>? _configurationFuture;
  bool _viewReady = false;
  bool _mapCreated = false;
  bool _mapAttached = false;
  bool _attachmentInProgress = false;
  final List<StreamSubscription<dynamic>> _attachmentSubscriptions = [];

  bool get isMapInitializationLive;
  bool get isMapConstructionAllowed => isMapInitializationLive;
  Future<EsriMapConfig> fetchMapConfiguration();
  TBasemap createInitialBasemap(BasemapType type, EsriMapConfig config);
  TMap createInitialMap(TBasemap basemap);
  void configureInitialMap(TMap map);
  void onMapInitializationStarted();
  void onMapConfigurationReceived(EsriMapConfig config);
  void onMapInitializationFailed(Object error);
  void onMapInitializationSucceeded();
  void installMapAuthentication();
  void registerMapListeners(void Function(StreamSubscription<dynamic>) track);
  void configureMapView();
  void assignMapToView(TMap map);
  void onMapAttached();
  void onMapAttachmentFailed(Object error);
  // Screens without a readiness implementation keep user actions gated.
  bool get isMapStartupLoading => true;
  bool get hasMapStartupError => false;

  bool get canUseMapController => isMapInitializationLive && _mapAttached;
  bool get canPerformMapActions => (_mapGalleryMode || canUseMapController) && !isMapStartupLoading && !hasMapStartupError;

  T? readMapController<T>(T? Function() read) => canUseMapController ? read() : null;
  T? performMapAction<T>(T Function() action) => canPerformMapActions ? action() : null;

  @visibleForTesting
  Future<void> initializeMap() => _fetchConfigThenInit();

  @visibleForTesting
  void notifyMapViewReady() => _onMapViewReady();

  @visibleForTesting
  void retryMapAttachment() => _attachMapIfReady();

  void disposeMapAttachment() {
    for (final subscription in _attachmentSubscriptions) {
      _cancelAttachmentSubscription(subscription);
    }
    _attachmentSubscriptions.clear();
  }

  @visibleForTesting
  bool get viewReady => _viewReady;

  @visibleForTesting
  bool get mapCreated => _mapCreated;

  @visibleForTesting
  bool get mapAttached => _mapAttached;

  bool get mapAttachmentComplete => _mapAttached && !_attachmentInProgress;

  @visibleForTesting
  TMap? get constructedMap => _mapCreated ? _map : null;

  @visibleForTesting
  Map<BasemapType, TBasemap> get cachedBasemaps => Map.unmodifiable(_basemaps);

  Future<void> _fetchConfigThenInit() {
    final pending = _configurationFuture;
    if (pending != null) return pending;
    if (!isMapInitializationLive) return Future.value();

    // Store the attempt before invoking callbacks that may throw synchronously.
    final attempt = Completer<void>();
    _configurationFuture = attempt.future;
    _runConfigurationAttempt(attempt);
    return attempt.future;
  }

  Future<void> _runConfigurationAttempt(Completer<void> attempt) async {
    try {
      onMapInitializationStarted();
      final config = await fetchMapConfiguration();
      if (!isMapConstructionAllowed) return;
      onMapConfigurationReceived(config);
      _initMap(config);
      onMapInitializationSucceeded();
    } catch (e) {
      if (isMapInitializationLive) onMapInitializationFailed(e);
    } finally {
      _configurationFuture = null;
      attempt.complete();
    }
  }

  void _initMap(EsriMapConfig config) {
    if (!isMapInitializationLive) return;
    if (!_mapCreated) {
      final basemap = createInitialBasemap(BasemapType.defaultMap, config);
      if (!isMapInitializationLive) return;
      final map = createInitialMap(basemap);
      if (!isMapInitializationLive) return;
      configureInitialMap(map);
      if (!isMapInitializationLive) return;
      _map = map;
      _basemaps[BasemapType.defaultMap] = basemap;
      _mapCreated = true;
    }
    _attachMapIfReady();
  }

  void _onMapViewReady() {
    if (!isMapInitializationLive) return;
    _viewReady = true;
    _attachMapIfReady();
  }

  void _attachMapIfReady() {
    if (!isMapConstructionAllowed || !_viewReady || !_mapCreated || _mapAttached || _attachmentInProgress) return;
    _attachmentInProgress = true;
    final newSubscriptions = <StreamSubscription<dynamic>>[];
    try {
      installMapAuthentication();
      registerMapListeners((subscription) {
        newSubscriptions.add(subscription);
        _attachmentSubscriptions.add(subscription);
      });
      configureMapView();
      if (!isMapInitializationLive) {
        disposeMapAttachment();
        return;
      }
      // Assignment starts SDK loading and may emit synchronous SDK events.
      _mapAttached = true;
      assignMapToView(_map);
    } catch (error) {
      _mapAttached = false;
      for (final subscription in newSubscriptions) {
        _attachmentSubscriptions.remove(subscription);
        _cancelAttachmentSubscription(subscription);
      }
      if (isMapInitializationLive) onMapAttachmentFailed(error);
      return;
    } finally {
      _attachmentInProgress = false;
    }
    if (isMapInitializationLive) onMapAttached();
  }

  void _cancelAttachmentSubscription(StreamSubscription<dynamic> subscription) {
    try {
      unawaited(
        subscription.cancel().catchError((Object error) {
          debugPrint('Map attachment listener cleanup failed: $error');
        }),
      );
    } catch (error) {
      debugPrint('Map attachment listener cleanup failed: $error');
    }
  }
}

/// SDK-free snapshot of a required base layer's current view state.
class EsriMapInitialLayerState {
  const EsriMapInitialLayerState({required this.status, this.error});

  final Set<LayerViewStatus> status;
  final Object? error;
}

/// Screen-owned startup observation with injectable SDK reads and loads.
mixin EsriMapInitialReadiness<TResource> {
  bool _initialMapReady = false;
  String? _startupError;
  bool _startupTimedOut = false;
  bool _startupRenderingFailed = false;
  bool _renderingRecoveryUnavailable = false;
  final _warnedInitialLayers = Set<TResource>.identity();
  final _reportedInitialFailures = <String>{};
  final _initialMapLoadAttempts = Map<TResource, Future<void>>.identity();
  final _queuedInitialMapRetries = Set<TResource>.identity();
  bool _observingInitialMap = false;

  bool get isInitialMapLive;
  bool get isInitialMapAttached;
  List<TResource> get requiredInitialMapResources;
  List<TResource> get requiredInitialMapLayers;
  LoadStatus initialResourceLoadStatus(TResource resource);
  Object? initialResourceLoadError(TResource resource);
  Future<void> loadInitialMapResource(TResource resource);
  Future<void> retryInitialMapResource(TResource resource);
  DrawStatus get initialMapDrawStatus;
  Object? get initialMapGeoModelError;
  EsriMapInitialLayerState? initialLayerViewState(TResource layer);
  void onInitialMapChanged();
  void onInitialMapFailure(Object error);
  void onInitialMapWarning(TResource layer, Object? error);

  bool get initialMapReady => _initialMapReady;
  String? get initialMapError => _startupError;
  bool get initialMapTimedOut => _startupTimedOut;
  int get pendingInitialMapLoadCount => _initialMapLoadAttempts.length;

  void reportInitialMapTimeout() {
    if (!isInitialMapLive || _initialMapReady || _startupError != null) return;
    _startupTimedOut = true;
    _startupError = 'Map is taking longer than expected. Try again.';
    onInitialMapChanged();
  }

  void clearInitialMapFeedback() {
    if (!isInitialMapLive || _initialMapReady || _startupError == null) return;
    _startupTimedOut = false;
    _startupRenderingFailed = false;
    _startupError = null;
    onInitialMapChanged();
  }

  void observeInitialMap({bool retryFailed = false}) {
    if (!isInitialMapLive || !isInitialMapAttached || _initialMapReady || _observingInitialMap) return;
    _observingInitialMap = true;
    final scheduled = <({TResource resource, Completer<void> attempt, bool retry})>[];
    var nextLoad = 0;
    try {
      // Old failed statuses are expected until the queued retries start.
      if (!retryFailed) _checkInitialMapReady();
      if (_initialMapReady) return;
      for (final resource in requiredInitialMapResources) {
        if (!isInitialMapLive || _initialMapReady) return;
        final status = initialResourceLoadStatus(resource);
        if (status == LoadStatus.loaded || (status == LoadStatus.failedToLoad && !retryFailed)) continue;
        if (_initialMapLoadAttempts.containsKey(resource)) continue;
        // Publish the attempt before calling an SDK load that may emit events.
        final attempt = Completer<void>();
        _initialMapLoadAttempts[resource] = attempt.future;
        final retry = status == LoadStatus.failedToLoad;
        if (retry) _queuedInitialMapRetries.add(resource);
        scheduled.add((resource: resource, attempt: attempt, retry: retry));
      }
      // Publish every attempt before any SDK call can emit synchronous events.
      for (final load in scheduled) {
        nextLoad++;
        if (!isInitialMapLive || _initialMapReady) {
          _initialMapLoadAttempts.remove(load.resource);
          _queuedInitialMapRetries.remove(load.resource);
          load.attempt.complete();
          continue;
        }
        _runInitialMapLoad(load.resource, load.attempt, retry: load.retry);
      }
      _checkInitialMapReady();
    } catch (error) {
      reportInitialMapFailure(error);
    } finally {
      // A status read can fail before dispatch; these placeholders own no SDK load.
      for (final load in scheduled.skip(nextLoad)) {
        _initialMapLoadAttempts.remove(load.resource);
        _queuedInitialMapRetries.remove(load.resource);
        load.attempt.complete();
      }
      _observingInitialMap = false;
    }
  }

  Future<void> _runInitialMapLoad(TResource resource, Completer<void> attempt, {bool retry = false}) async {
    var succeeded = false;
    try {
      await (retry ? retryInitialMapResource(resource) : loadInitialMapResource(resource));
      succeeded = true;
    } catch (error) {
      reportInitialMapFailure(error);
    } finally {
      _initialMapLoadAttempts.remove(resource);
      _queuedInitialMapRetries.remove(resource);
      attempt.complete();
    }
    if (!isInitialMapLive || _initialMapReady) return;
    if (succeeded) {
      // Loaded maps/basemaps may expose additional required base layers.
      observeInitialMap();
    } else {
      notifyInitialMapStateChanged();
    }
  }

  void notifyInitialMapStateChanged() {
    try {
      _checkInitialMapReady();
    } catch (error) {
      reportInitialMapFailure(error, rendering: true);
    }
  }

  void reportInitialMapFailure(Object error, {bool rendering = false}) {
    if (!isInitialMapLive || _initialMapReady) return;
    if (_reportedInitialFailures.add(error.toString())) onInitialMapFailure(error);
    if (!isInitialMapLive || _initialMapReady) return;
    final renderingMessage = _renderingRecoveryUnavailable
        ? 'Map could not display. Rendering recovery is unavailable in this version.'
        : 'Map could not display. Please try again.';
    _startupRenderingFailed = rendering || _startupRenderingFailed;
    final message = _startupRenderingFailed ? renderingMessage : 'Map could not load. Please try again.';
    if (_startupError == message) return;
    _startupTimedOut = false;
    _startupError = message;
    onInitialMapChanged();
  }

  void _checkInitialMapReady() {
    if (!isInitialMapLive || !isInitialMapAttached || _initialMapReady) return;

    var resourcesLoaded = true;
    var hasFailure = false;
    for (final resource in requiredInitialMapResources) {
      if (!isInitialMapLive || _initialMapReady) return;
      final status = initialResourceLoadStatus(resource);
      resourcesLoaded = resourcesLoaded && status == LoadStatus.loaded;
      if (_queuedInitialMapRetries.contains(resource)) {
        if (status == LoadStatus.failedToLoad) continue;
        _queuedInitialMapRetries.remove(resource);
      }
      if (status == LoadStatus.failedToLoad) {
        hasFailure = true;
        reportInitialMapFailure(
          initialResourceLoadError(resource) ?? StateError('Required map resource failed to load'),
        );
      }
    }

    if (!isInitialMapLive || _initialMapReady) return;
    final geoError = initialMapGeoModelError;
    if (geoError != null) {
      hasFailure = true;
      reportInitialMapFailure(geoError, rendering: true);
    }

    var layersActive = true;
    for (final layer in requiredInitialMapLayers) {
      if (!isInitialMapLive || _initialMapReady) return;
      final state = initialLayerViewState(layer);
      if (state == null) {
        layersActive = false;
        continue;
      }
      final warning = state.status.contains(LayerViewStatus.warning);
      final error = state.status.contains(LayerViewStatus.error) || (state.error != null && !warning);
      if (error) {
        hasFailure = true;
        reportInitialMapFailure(state.error ?? StateError('Required base layer failed to display'), rendering: true);
      } else if (warning && _warnedInitialLayers.add(layer)) {
        onInitialMapWarning(layer, state.error);
      }
      layersActive = layersActive && state.status.contains(LayerViewStatus.active) && !error;
    }

    if (!isInitialMapLive || _initialMapReady) return;
    if (!hasFailure && resourcesLoaded && layersActive && initialMapDrawStatus == DrawStatus.completed) {
      _initialMapReady = true;
      _startupTimedOut = false;
      _startupRenderingFailed = false;
      _renderingRecoveryUnavailable = false;
      _startupError = null;
      onInitialMapChanged();
    }
  }
}

/// Screen-owned retry wait, separate from configuration and SDK load futures.
mixin EsriMapStartupRetry<TResource> on EsriMapInitialReadiness<TResource> {
  Completer<void>? _startupRetryWait;
  bool _startupRetryDisposed = false;

  bool get isStartupRetryMapCreated;
  Future<void> initializeStartupRetryMap();
  void attachStartupRetryMap();
  void onStartupRetryChanged();

  bool get isStartupRetryPending => _mapGalleryMode ? _galleryRetry : _startupRetryWait != null;

  @visibleForTesting
  Future<void> retryStartup() => _retryStartup();

  Future<void> _retryStartup() {
    final pending = _startupRetryWait;
    if (pending != null) return pending.future;
    if (!isInitialMapLive || _startupRetryDisposed || initialMapReady) return Future.value();

    // Publish the wait before feedback or SDK callbacks can reenter Reload.
    final wait = Completer<void>();
    _startupRetryWait = wait;
    final renderingFailed = _startupRenderingFailed;
    clearInitialMapFeedback();
    if (_isCurrentStartupRetry(wait)) {
      onStartupRetryChanged();
      _runStartupRetry(wait, renderingFailed: renderingFailed);
    }
    return wait.future;
  }

  bool _isCurrentStartupRetry(Completer<void> wait) =>
      isInitialMapLive && !_startupRetryDisposed && identical(_startupRetryWait, wait);

  Future<void> _runStartupRetry(Completer<void> wait, {required bool renderingFailed}) async {
    try {
      if (!_isCurrentStartupRetry(wait)) return;
      _renderingRecoveryUnavailable =
          renderingFailed &&
          isInitialMapAttached &&
          requiredInitialMapResources.every((resource) => initialResourceLoadStatus(resource) == LoadStatus.loaded);
      if (!isStartupRetryMapCreated) await initializeStartupRetryMap();
      if (!_isCurrentStartupRetry(wait)) return;
      if (!isInitialMapAttached) attachStartupRetryMap();
      if (!_isCurrentStartupRetry(wait)) return;
      observeInitialMap(retryFailed: true);
      notifyStartupRetryStateChanged();
    } catch (error) {
      if (_isCurrentStartupRetry(wait)) reportInitialMapFailure(error);
    }
  }

  void notifyStartupRetryStateChanged() {
    if (!isInitialMapLive || _startupRetryDisposed) return;
    if (initialMapReady || initialMapError != null) _finishStartupRetry();
  }

  void _finishStartupRetry({bool notify = true}) {
    final wait = _startupRetryWait;
    if (wait == null) return;
    _startupRetryWait = null;
    wait.complete();
    if (notify && isInitialMapLive && !_startupRetryDisposed) onStartupRetryChanged();
  }

  void disposeStartupRetry() {
    if (_startupRetryDisposed) return;
    _startupRetryDisposed = true;
    _finishStartupRetry(notify: false);
  }
}

/// Screen-owned SDK loads and captured location sources.
mixin EsriMapLifecycleCleanup<TResource, TSource> {
  final _ownedMapResources = Set<TResource>.identity();
  final _ownedMapLoads = Map<TResource, Future<void>>.identity();
  final _ownedLocationSources = Set<TSource>.identity();
  final _locationStartFutures = Map<TSource, Future<void>>.identity();
  final _locationStopFutures = Map<TSource, Future<void>>.identity();
  TSource? _activeOwnedLocationSource;
  bool _mapLifecycleDisposed = false;
  bool get isMapLifecycleLive;
  LoadStatus ownedMapResourceStatus(TResource resource);
  Future<void> startOwnedMapResourceLoad(TResource resource, {required bool retry});
  void cancelOwnedMapResource(TResource resource);
  Future<void> startMapLocationSource(TSource source);
  Future<void> stopMapLocationSource(TSource source);
  void logMapCleanupFailure(Object error);

  bool get _canStartOwnedWork => isMapLifecycleLive && !_mapLifecycleDisposed;
  int get ownedMapResourceCount => _ownedMapResources.length;

  void trackOwnedMapResource(TResource resource) {
    if (_canStartOwnedWork) _ownedMapResources.add(resource);
  }

  void pruneOwnedMapResources() {
    if (!_canStartOwnedWork) return;
    _ownedMapResources.removeWhere((resource) {
      final status = ownedMapResourceStatus(resource);
      return status == LoadStatus.loaded || status == LoadStatus.failedToLoad;
    });
  }

  Future<void> loadOwnedMapResource(TResource resource, {bool retry = false}) {
    if (!_canStartOwnedWork) return Future.error(StateError('Map screen has been removed'));
    final pending = _ownedMapLoads[resource];
    if (pending != null) return pending;
    final attempt = Completer<void>();
    _ownedMapLoads[resource] = attempt.future;
    trackOwnedMapResource(resource);
    _runOwnedMapLoad(resource, attempt, retry: retry);
    return attempt.future;
  }

  Future<void> _runOwnedMapLoad(TResource resource, Completer<void> attempt, {required bool retry}) async {
    try {
      await startOwnedMapResourceLoad(resource, retry: retry);
      attempt.complete();
    } catch (error, stack) {
      attempt.completeError(error, stack);
    } finally {
      _ownedMapLoads.remove(resource);
      _ownedMapResources.remove(resource);
    }
  }

  Future<void> startOwnedLocationSource(TSource source) {
    if (!_canStartOwnedWork) return Future.value();
    adoptOwnedLocationSource(source);
    if (!_canStartOwnedWork) return Future.value();
    final pending = _locationStartFutures[source];
    if (pending != null) return pending;
    // Keep the original future; caller timeouts cannot detach late-start cleanup.
    final start = startMapLocationSource(source);
    _locationStartFutures[source] = start;
    unawaited(_observeLocationStart(source, start));
    return start;
  }

  Future<void> _observeLocationStart(TSource source, Future<void> start) async {
    try {
      await start;
    } catch (error) {
      logMapCleanupFailure(error);
    } finally {
      _locationStartFutures.remove(source);
      if (!_canStartOwnedWork || !identical(source, _activeOwnedLocationSource)) {
        await _stopOwnedLocationSource(source);
      }
    }
  }

  void adoptOwnedLocationSource(TSource source) {
    if (!_canStartOwnedWork) return;
    final previous = _activeOwnedLocationSource;
    _activeOwnedLocationSource = source;
    _ownedLocationSources.add(source);
    if (previous != null && !identical(previous, source)) unawaited(_stopOwnedLocationSource(previous));
  }

  Future<void> _stopOwnedLocationSource(TSource source) {
    final pending = _locationStopFutures[source];
    if (pending != null) return pending;
    final stop = Completer<void>();
    _locationStopFutures[source] = stop.future;
    _runLocationStop(source, stop);
    return stop.future;
  }

  Future<void> _runLocationStop(TSource source, Completer<void> stop) async {
    try {
      await stopMapLocationSource(source);
    } catch (error) {
      logMapCleanupFailure(error);
    } finally {
      _locationStopFutures.remove(source);
      if (!identical(source, _activeOwnedLocationSource) && !_locationStartFutures.containsKey(source)) {
        _ownedLocationSources.remove(source);
      }
      stop.complete();
    }
  }

  void disposeMapLifecycle() {
    if (_mapLifecycleDisposed) return;
    _mapLifecycleDisposed = true;
    final resources = Set<TResource>.identity()
      ..addAll(_ownedMapResources)
      ..addAll(_ownedMapLoads.keys);
    _ownedMapResources.clear();
    for (final resource in resources) {
      try {
        final status = ownedMapResourceStatus(resource);
        if (status == LoadStatus.loading || (status == LoadStatus.notLoaded && _ownedMapLoads.containsKey(resource))) {
          cancelOwnedMapResource(resource);
        }
      } catch (error) {
        logMapCleanupFailure(error);
      }
    }
    final sources = _ownedLocationSources.toList();
    _activeOwnedLocationSource = null;
    _ownedLocationSources.clear();
    for (final source in sources) {
      unawaited(_stopOwnedLocationSource(source));
    }
  }

  Future<List<TLayer>> buildOwnedPortalLayers<TLayer>({
    required TResource portalItem,
    required bool Function(TResource) isWebMap,
    required TResource Function(TResource) createMap,
    required List<TLayer> Function(TResource) detachLayers,
    required TLayer Function(TResource) createLayer,
    bool Function()? shouldContinue,
  }) async {
    bool canContinue() => _canStartOwnedWork && (shouldContinue?.call() ?? true);
    if (!canContinue()) return [];
    await loadOwnedMapResource(portalItem);
    if (!canContinue()) return [];
    if (!isWebMap(portalItem)) return [createLayer(portalItem)];
    final map = createMap(portalItem);
    if (!canContinue()) return [];
    await loadOwnedMapResource(map);
    if (!canContinue()) return [];
    return detachLayers(map);
  }
}

/// Shared optional construction and selection, with SDK-free adapters.
mixin EsriMapOptionalLoads<TBasemap, TLayer> {
  final _optionalBasemapConstruction = <BasemapType, Future<TBasemap>>{};
  final _optionalLayerConstruction = <String, Future<List<TLayer>>>{};
  final _attachedOptionalLayers = Set<TLayer>.identity();
  int _activeOptionalLoads = 0;
  final _optionalLoadWaiters = <Completer<void>>[];
  int _optionalResourceEpoch = 0;
  int _basemapSelectionRequest = 0;
  bool get isOptionalMapLive;
  bool get isOptionalMapReady;
  bool get optionalBasemapsEnabled;
  bool get optionalOperationalLayersEnabled;
  bool isOptionalLayerEnabled(String key);
  Map<BasemapType, TBasemap> get optionalBasemapCache;
  Map<String, List<TLayer?>> get optionalLayerCache;
  BasemapType get selectedOptionalBasemap;
  Future<TBasemap> constructOptionalBasemap(BasemapType type);
  Future<List<TLayer?>> constructOptionalLayers(String key);
  LoadStatus optionalBasemapLoadStatus(TBasemap basemap);
  LoadStatus optionalLayerLoadStatus(TLayer layer);
  Future<void> loadOptionalBasemap(TBasemap basemap);
  Future<void> loadOptionalLayer(TLayer layer);
  void attachOptionalLayer(TLayer layer);
  void assignOptionalBasemap(BasemapType type, TBasemap basemap);
  void onOptionalMapFailure(String key, Object error, {required bool userInitiated});
  void releaseOptionalBasemap(TBasemap basemap) {}
  void detachOptionalLayer(TLayer layer) {}
  bool isOptionalLayerSelected(String key) => false;

  void _requireOptionalWork({int? epoch}) {
    if (!isOptionalMapLive || !isOptionalMapReady || (epoch != null && epoch != _optionalResourceEpoch)) {
      throw StateError('Map is not available');
    }
  }

  Future<TBasemap> _getOptionalBasemap(BasemapType type) {
    _requireOptionalWork();
    if (type != BasemapType.defaultMap && !optionalBasemapsEnabled) {
      throw StateError('Alternate basemaps are disabled');
    }
    final cached = optionalBasemapCache[type];
    if (cached != null) return Future.value(cached);
    final pending = _optionalBasemapConstruction[type];
    if (pending != null) return pending;
    final attempt = Completer<TBasemap>();
    _optionalBasemapConstruction[type] = attempt.future;
    _runOptionalBasemapConstruction(type, attempt);
    return attempt.future;
  }

  Future<void> _runOptionalBasemapConstruction(BasemapType type, Completer<TBasemap> attempt) async {
    final epoch = _optionalResourceEpoch;
    try {
      final basemap = await constructOptionalBasemap(type);
      _requireOptionalWork(epoch: epoch);
      optionalBasemapCache[type] = basemap;
      attempt.complete(basemap);
    } catch (error, stack) {
      attempt.completeError(error, stack);
    } finally {
      _optionalBasemapConstruction.remove(type);
    }
  }

  Future<T> _withOptionalLoadSlot<T>(Future<T> Function() load) async {
    final epoch = _optionalResourceEpoch;
    _requireOptionalWork();
    if (_activeOptionalLoads >= 2) {
      final waiter = Completer<void>();
      _optionalLoadWaiters.add(waiter);
      await waiter.future;
    } else {
      _activeOptionalLoads++;
    }
    try {
      _requireOptionalWork(epoch: epoch);
      final result = await load();
      _requireOptionalWork(epoch: epoch);
      return result;
    } finally {
      if (_optionalLoadWaiters.isNotEmpty) {
        _optionalLoadWaiters.removeAt(0).complete();
      } else {
        _activeOptionalLoads--;
      }
    }
  }

  Future<TBasemap> _ensureOptionalBasemap(BasemapType type) => _withOptionalLoadSlot(() async {
    final basemap = await _getOptionalBasemap(type);
    _requireOptionalWork();
    if (optionalBasemapLoadStatus(basemap) != LoadStatus.loaded) await loadOptionalBasemap(basemap);
    _requireOptionalWork();
    return basemap;
  });

  Future<List<TLayer>> _getOptionalLayers(String key) {
    _requireOptionalWork();
    if (!optionalOperationalLayersEnabled || !isOptionalLayerEnabled(key)) {
      throw StateError('Layer $key is disabled');
    }
    final cached = optionalLayerCache[key];
    if (cached != null) return Future.value(cached.cast<TLayer>());
    final pending = _optionalLayerConstruction[key];
    if (pending != null) return pending;
    final attempt = Completer<List<TLayer>>();
    _optionalLayerConstruction[key] = attempt.future;
    _runOptionalLayerConstruction(key, attempt);
    return attempt.future;
  }

  Future<void> _runOptionalLayerConstruction(String key, Completer<List<TLayer>> attempt) async {
    final epoch = _optionalResourceEpoch;
    try {
      final layers = await constructOptionalLayers(key);
      _requireOptionalWork(epoch: epoch);
      if (layers.isEmpty || layers.any((layer) => layer == null)) {
        throw StateError('Layer $key has no valid operational layers');
      }
      final valid = layers.cast<TLayer>();
      optionalLayerCache[key] = valid;
      attempt.complete(valid);
    } catch (error, stack) {
      attempt.completeError(error, stack);
    } finally {
      _optionalLayerConstruction.remove(key);
    }
  }

  Future<List<TLayer>> ensureOptionalLayers(String key) => _withOptionalLoadSlot(() async {
    final layers = await _getOptionalLayers(key);
    _requireOptionalWork();
    for (final layer in layers) {
      if (!_attachedOptionalLayers.contains(layer)) {
        attachOptionalLayer(layer);
        _attachedOptionalLayers.add(layer);
      }
    }
    for (final layer in layers) {
      _requireOptionalWork();
      if (optionalLayerLoadStatus(layer) != LoadStatus.loaded) await loadOptionalLayer(layer);
    }
    _requireOptionalWork();
    return layers;
  });

  void trimOptionalBasemaps() {
    for (final type in optionalBasemapCache.keys.toList()) {
      if (type == BasemapType.defaultMap || type == selectedOptionalBasemap) continue;
      final basemap = optionalBasemapCache.remove(type);
      if (basemap != null) releaseOptionalBasemap(basemap);
    }
  }

  void releaseOptionalLayers(String key) {
    for (final layer in optionalLayerCache.remove(key) ?? <TLayer?>[]) {
      if (layer == null) continue;
      _attachedOptionalLayers.remove(layer);
      detachOptionalLayer(layer);
    }
  }

  void evictUnusedOptionalResources() {
    _optionalResourceEpoch++;
    _basemapSelectionRequest++;
    trimOptionalBasemaps();
    for (final key in optionalLayerCache.keys.toList()) {
      if (!isOptionalLayerSelected(key)) releaseOptionalLayers(key);
    }
  }

  Future<void> selectOptionalBasemap(BasemapType type) async {
    // Even reselecting the displayed type invalidates an older pending request.
    final request = ++_basemapSelectionRequest;
    if (!isOptionalMapLive || !isOptionalMapReady || type == selectedOptionalBasemap) return;
    if (type != BasemapType.defaultMap && !optionalBasemapsEnabled) return;
    try {
      final basemap = await _ensureOptionalBasemap(type);
      if (!isOptionalMapLive || request != _basemapSelectionRequest) return;
      assignOptionalBasemap(type, basemap);
      trimOptionalBasemaps();
    } catch (error) {
      if (isOptionalMapLive && request == _basemapSelectionRequest) {
        onOptionalMapFailure(type.name, error, userInitiated: true);
      }
    }
  }
}

/// Screen-owned visible startup wait with SDK-free lifecycle/navigation tests.
mixin EsriMapStartupVisibility on WidgetsBindingObserver {
  BottomNavigationBarProvider? _startupNavigation;
  WidgetsBinding? _startupObserverBinding;
  AppLifecycleState? _startupLifecycleState;
  Timer? _startupWaitTimer;
  bool _startupVisibilityDisposed = false;

  WidgetsBinding get startupVisibilityBinding => WidgetsBinding.instance;
  bool get isStartupWaitLive;
  bool get isStartupWaitReady;
  bool get hasStartupWaitError;
  void onStartupWaitTimedOut();

  bool get startupWaitPending => _startupWaitTimer != null;

  void initializeStartupVisibility() {
    if (!isStartupWaitLive || _startupVisibilityDisposed || _startupObserverBinding != null) return;
    final binding = startupVisibilityBinding;
    _startupObserverBinding = binding;
    binding.addObserver(this);
    // A lifecycle event may already have occurred before this screen mounted.
    _startupLifecycleState = binding.lifecycleState;
    _syncStartupTimer();
  }

  void observeStartupNavigation(BottomNavigationBarProvider navigation) {
    if (!isStartupWaitLive || _startupVisibilityDisposed) return;
    if (!identical(_startupNavigation, navigation)) {
      _startupNavigation?.removeListener(_onStartupNavigationChanged);
      _startupNavigation = navigation;
      navigation.addListener(_onStartupNavigationChanged);
    }
    _syncStartupTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!isStartupWaitLive || _startupVisibilityDisposed) return;
    _startupLifecycleState = state;
    _syncStartupTimer();
  }

  void _onStartupNavigationChanged() {
    if (!isStartupWaitLive || _startupVisibilityDisposed) return;
    _syncStartupTimer();
  }

  void notifyStartupWaitStateChanged() => _syncStartupTimer();

  bool get _canRunStartupWait =>
      isStartupWaitLive &&
      !_startupVisibilityDisposed &&
      _startupNavigation?.currentIndex == NavigatorConstants.MAP_TAB &&
      _startupLifecycleState == AppLifecycleState.resumed &&
      !isStartupWaitReady &&
      !hasStartupWaitError;

  void _syncStartupTimer() {
    if (!_canRunStartupWait) {
      _startupWaitTimer?.cancel();
      _startupWaitTimer = null;
      return;
    }
    // Progress, rebuilds, and repeated notifications retain the current deadline.
    _startupWaitTimer ??= Timer(const Duration(seconds: 20), () {
      _startupWaitTimer = null;
      if (_canRunStartupWait) onStartupWaitTimedOut();
    });
  }

  void disposeStartupVisibility() {
    if (_startupVisibilityDisposed) return;
    _startupVisibilityDisposed = true;
    _startupWaitTimer?.cancel();
    _startupWaitTimer = null;
    _startupNavigation?.removeListener(_onStartupNavigationChanged);
    _startupNavigation = null;
    _startupObserverBinding?.removeObserver(this);
    _startupObserverBinding = null;
  }
}

/// Primary StatefulWidget for the interactive Esri Campus Map screen.
class EsriMap extends StatefulWidget {
  /// Constructs an [EsriMap] instance.
  const EsriMap({Key? key}) : super(key: key);

  @override
  State<EsriMap> createState() => _EsriMapHostState();
}

class _EsriMapSession {
  Viewpoint? viewpoint;
  BasemapType basemap = BasemapType.defaultMap;
  final visibleLayers = <String>{};
  String query = '';
  List<MapSearchResult> searchResults = [];
  List<MapSearchResult> mappedResults = [];
  List<MapSearchResult> categoryResults = [];
  MapSearchResult? selectedResult;
  EsriSearchCategory? category;
  bool showResults = false;
  bool showCategoryList = false;
  final mapPointResults = <String, List<MapSearchResult>>{};
  String? activeMapPointLayer;
  bool showPoiSheet = false;
  bool mapPointsSuppressed = false;
  String fromText = '';
  String toText = '';
  (double, double)? fromLatLng;
  MapSearchResult? routeDestination;
  String travelMode = 'Walking';
  bool showRouteFields = false;
  String? activeRouteField;
  bool hasRoute = false;
  bool routeFailed = false;
  bool routePending = false;
  double routeMinutes = 0;
  List<dynamic> maneuvers = [];
  List<({Geometry? geometry, ArcGISSymbol? symbol})> routeGraphics = [];
  Map<String, bool> transitRoutes = {};
}

class _EsriMapHostState extends State<EsriMap> {
  final _session = _EsriMapSession();
  String? _error;
  int _generation = 0;
  bool _resetPending = false;
  bool _controlsLoaded = false;

  @override
  void initState() {
    super.initState();
    LaunchDiagnostics.mark('Map host entered');
    EsriMapConfigService.instance.addListener(_onControlsChanged);
    unawaited(_prepareControls());
  }

  Future<void> _prepareControls() async {
    await EsriMapConfigService.instance.loadRuntimeControls();
    if (!mounted) return;
    try {
      await EsriMapConfigService.instance.fetch();
    } catch (error) {
      if (mounted) _error = 'Map configuration could not load. Search is still available below.';
    }
    if (mounted) setState(() => _controlsLoaded = true);
  }

  void _onControlsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    EsriMapConfigService.instance.removeListener(_onControlsChanged);
    super.dispose();
  }

  void _recreateMap() {
    if (!mounted || _resetPending) return;
    setState(() {
      _resetPending = true;
      _generation++;
      _error = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _resetPending = false);
    });
  }

  Future<bool> _openExternal(MapSearchResult result) {
    if (!result.latitude.isFinite || !result.longitude.isFinite) return Future.value(false);
    final uri = Theme.of(context).platform == TargetPlatform.iOS
        ? Uri.https('maps.apple.com', '/', {'ll': '${result.latitude},${result.longitude}', 'q': result.name})
        : Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': '${result.latitude},${result.longitude}'});
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  List<MapSearchResult> get _fallbackResults {
    if (_session.showPoiSheet) {
      final points = _session.mapPointResults[_session.activeMapPointLayer];
      if (points != null && points.isNotEmpty) return points;
    }
    if (_session.showCategoryList && _session.categoryResults.isNotEmpty) return _session.categoryResults;
    if (_session.searchResults.isNotEmpty) return _session.searchResults;
    if (_session.mappedResults.isNotEmpty) return _session.mappedResults;
    if (_session.categoryResults.isNotEmpty) return _session.categoryResults;
    return [if (_session.selectedResult != null) _session.selectedResult!];
  }

  @override
  Widget build(BuildContext context) {
    final generation = _generation;
    final controls = EsriMapConfigService.instance.runtimeControls;
    return EsriMapLifecycleHost(
      isActiveTab: context.select<BottomNavigationBarProvider, bool>(
        (navigation) => navigation.currentIndex == NavigatorConstants.MAP_TAB,
      ),
      restartToken: generation,
      builder: (_) => _resetPending || !_controlsLoaded
          ? const SizedBox.expand()
          : _error == null && controls.mapEnabled
          ? _EsriMapScreen(
              session: _session,
              onFailure: (message) {
                if (mounted && generation == _generation && !_resetPending) setState(() => _error = message);
              },
            )
          : EsriMapFallback(
              message: _error ?? 'Map is currently unavailable. Search is still available below.',
              initialQuery: _session.query,
              initialResults: _fallbackResults,
              search: EsriMapSearchService.fetchSearchResults,
              openExternal: _openExternal,
              onRetry: _recreateMap,
              isRetryPending: _resetPending || !controls.mapEnabled,
              onQueryChanged: (query) => _session.query = query,
              onResultsChanged: (results) {
                _session.routeGraphics.clear();
                _session.hasRoute = false;
                _session.routeFailed = false;
                _session.routePending = false;
                _session.showRouteFields = false;
                _session.searchResults = results;
                _session.mappedResults = results;
                _session.showResults = true;
                _session.category = null;
                _session.categoryResults = [];
                _session.showCategoryList = false;
                _session.showPoiSheet = false;
                _session.selectedResult = null;
              },
            ),
    );
  }
}

class _EsriMapScreen extends StatefulWidget {
  const _EsriMapScreen({required this.session, required this.onFailure});
  final _EsriMapSession session;
  final ValueChanged<String> onFailure;

  @override
  State<_EsriMapScreen> createState() {
    LaunchDiagnostics.mark('Map screen state creation starting');
    try {
      final state = _EsriMapState();
      LaunchDiagnostics.mark('Map screen state created');
      return state;
    } catch (error) {
      return _EsriMapConstructionErrorState(error);
    }
  }
}

class _EsriMapConstructionErrorState extends State<_EsriMapScreen> {
  _EsriMapConstructionErrorState(this.error);
  final Object error;

  @override
  void initState() {
    super.initState();
    debugPrint('Map controller construction failed: $error');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onFailure('Map could not start. Search is still available below.');
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

class _EsriMapState extends State<_EsriMapScreen>
    with
        AutomaticKeepAliveClientMixin,
        WidgetsBindingObserver,
        EsriMapInitialization<ArcGISMap, Basemap>,
        EsriMapInitialReadiness<Loadable>,
        EsriMapStartupRetry<Loadable>,
        EsriMapLifecycleCleanup<Loadable, SystemLocationDataSource>,
        EsriMapOptionalLoads<Basemap, Layer>,
        EsriMapStartupVisibility {
  // ---------------------------------------------------------------------------
  // Controllers & Overlay Graphics
  // ---------------------------------------------------------------------------
  final _mapViewController = ArcGISMapView.createController();
  final _graphicsOverlay = GraphicsOverlay();
  final _routeGraphicsOverlay = GraphicsOverlay();
  final _poiGraphicsOverlay = GraphicsOverlay();
  static const _MAX_DISPLAYED_MARKERS = 250;

  final _searchController = TextEditingController();
  final _fromController = TextEditingController();
  final _toController = TextEditingController();

  final _focusNode = FocusNode();
  final _fromFocusNode = FocusNode();
  final _toFocusNode = FocusNode();

  final _categorySheetController = DraggableScrollableController();
  // A sheet swap mounts the new sheet before the old one is disposed.
  final _poiSheetController = DraggableScrollableController();
  final _detailSheetMinimized = ValueNotifier<bool>(false);

  // ---------------------------------------------------------------------------
  // Map State & Services
  // ---------------------------------------------------------------------------
  EsriMapConfig? _config;
  var _locationDataSource = SystemLocationDataSource();

  // Search State
  static const _MINIMUM_SEARCH_LOADING_DURATION = Duration(milliseconds: 400);
  List<MapSearchResult> _searchResults = [];
  List<String> _allPoiClasses = [];
  List<String> _matchingPoiClasses = [];
  bool _showResults = false;
  bool _isSearching = false;
  bool _showSuggestions = false;
  List<MapSearchResult> _recentSearches = [];
  Timer? _searchDebounce;
  int _searchRequestId = 0;
  final SearchPrefetchCache _prefetch = SearchPrefetchCache();

  // Active Category & Pin Plotting State
  MapSearchResult? _selectedResultValue;
  MapSearchResult? get _selectedResult => _selectedResultValue;
  set _selectedResult(MapSearchResult? value) {
    _selectedResultValue = value;
    if (value != null) _detailSheetMinimized.value = false;
  }

  MapSearchResult? _lastSelectedResult;
  List<MapSearchResult> _mappedResults = [];
  List<MapSearchResult> _allCategoryResults = [];
  bool _showCategoryList = false;
  EsriSearchCategory? _activeCategory;

  // Map-point detail layer state
  final Map<String, List<MapSearchResult>> _mapPointResults = {};
  final Map<String, int> _mapPointLoadIds = {};
  String? _activeMapPointLayerKey;
  bool _showPoiSheet = false;
  bool _mapPointsSuppressed = false;

  List<MapSearchResult> get _poiResults => _mapPointResults[_activeMapPointLayerKey] ?? const [];

  LayerEntry? get _activeMapPointEntry {
    final key = _activeMapPointLayerKey;
    return key == null ? null : _config?.layers[key];
  }

  Color? get _activeMapPointColor {
    final color = _activeMapPointEntry?.color?.trim();
    return color == null || color.isEmpty ? null : colorFromHex(color);
  }

  EsriSearchCategory get _pointsOfInterestCategory {
    final entry = _activeMapPointEntry;
    return EsriSearchCategory(
      label: entry?.label ?? 'Points of Interest',
      icon: iconDataForName(entry?.icon ?? 'place'),
      poiClassValue: _activeMapPointLayerKey ?? 'pointsOfInterest',
      color: colorFromHex(entry?.color),
    );
  }

  // FAB & Viewpoint State
  // FAB & Viewpoint State
  bool _isLocatingUser = false;
  bool _isLocationActive = false;
  bool _isRecenterActive = false;
  bool _ignoreViewpointReset = false;
  final _viewpointDisplay = EsriMapViewpointDisplay();
  double get _mapRotation => _viewpointDisplay.rotation.value;
  set _mapRotation(double value) => _viewpointDisplay.update(rotation: value);
  double get _currentScale => _viewpointDisplay.scale.value;
  set _currentScale(double value) => _viewpointDisplay.update(scale: value);
  late final _locationCacheWriter = EsriMapLocationCacheWriter(
    write: _saveLocationToHive,
    onError: (error) => debugPrint('Map location cache: $error'),
  );
  bool _isDisposed = false;
  bool _isLeavingScreen = false;
  EsriMapRuntimeControls _controls = EsriMapConfigService.instance.runtimeControls;
  bool _controlsPendingApplication = false;

  // Routing State
  bool _isRouting = false;
  bool _hasRoute = false;
  bool _routeFailed = false;
  String _travelMode = 'Walking';
  double _routeTravelTimeMinutes = 0;
  List<dynamic> _routeManeuvers = [];
  bool _showRouteFields = false;
  String? _activeRouteField;
  (double, double)? _fromLatLng;
  MapSearchResult? _routeDestination;
  ArcGISPoint? _loadingLocation;

  // Basemaps & Operational Layers State
  BasemapType _currentBasemapType = BasemapType.defaultMap;
  bool _showLayersPanel = false;
  bool _showTransitLegendPanel = false;
  bool _showMapPointLayerPanel = false;
  final Map<String, bool> _layerVisible = {};
  final Map<String, bool> _layerLoading = {};
  final Map<String, List<Layer?>> _layerInstances = {};

  // Legend State
  List<dynamic> _transitLegend = [];
  Map<String, ui.Image> _transitLegendSwatches = {};
  Map<String, List<dynamic>> _transitRouteLayers = {};
  Map<String, bool> _transitRouteVisibility = {};
  bool _isTransitLegendLoading = false;
  int _legendGeneration = 0;

  // 3D Scene Widgets & Keys
  String _sceneMode = 'default';
  EsriSceneWidget? _scene3DWidget;
  EsriSceneWidget? _sceneDroneWidget;
  final _scene3DKey = GlobalKey<EsriSceneWidgetState>();
  final _sceneDroneKey = GlobalKey<EsriSceneWidgetState>();

  /// Returns list of mapped search categories constructed from server configuration.
  List<EsriSearchCategory> get _categories {
    final isConfigNull = _config == null;
    if (isConfigNull) return [];
    final categories = _config!.searchCategories
        .map(
          (c) => EsriSearchCategory(
            label: c.poiClass == EsriMapSearchService.DINING_AND_BEVERAGE_CLASS ? 'Food' : c.label,
            icon: iconDataForName(c.icon),
            poiClassValue: c.poiClass,
            color: colorFromHex(c.color),
          ),
        )
        .toList();
    // This local category remains available with older remote configurations.
    if (!categories.any((category) => category.poiClassValue == EsriMapSearchService.LECTURE_HALLS_CLASS)) {
      categories.add(
        const EsriSearchCategory(
          label: 'Lecture Halls',
          icon: Icons.school,
          poiClassValue: EsriMapSearchService.LECTURE_HALLS_CLASS,
          color: Color(0xFF5D67A8),
        ),
      );
    }
    return categories;
  }

  @override
  bool get wantKeepAlive => true;

  // ---------------------------------------------------------------------------
  // Lifecycle & Initialization
  // ---------------------------------------------------------------------------

  @override
  void initState() {
    super.initState();
    if (_mapGalleryMode) {
      _mapGalleryState = this;
      _config = EsriMapConfigService.instance.cached;
      _currentScale = 24000;
      return;
    }
    EsriMapConfigService.instance.addListener(_applyRuntimeControls);
    final session = widget.session;
    _searchController.text = session.query;
    _searchResults = session.searchResults.toList();
    _mappedResults = session.mappedResults.toList();
    _allCategoryResults = session.categoryResults.toList();
    _selectedResult = session.selectedResult;
    _activeCategory = session.category;
    _showResults = session.showResults;
    _showCategoryList = session.showCategoryList;
    _mapPointResults.addAll(session.mapPointResults);
    _activeMapPointLayerKey = session.activeMapPointLayer;
    _showPoiSheet = session.showPoiSheet;
    _mapPointsSuppressed = session.mapPointsSuppressed;
    _fromController.text = session.fromText;
    _toController.text = session.toText;
    _fromLatLng = session.fromLatLng;
    _routeDestination = session.routeDestination;
    _travelMode = session.travelMode;
    _showRouteFields = session.showRouteFields;
    _activeRouteField = session.activeRouteField;
    _hasRoute = session.hasRoute && !session.routePending && session.routeGraphics.isNotEmpty;
    _routeFailed = session.routeFailed || session.routePending;
    _routeTravelTimeMinutes = session.routeMinutes;
    _routeManeuvers = session.maneuvers.toList();
    _transitRouteVisibility.addAll(session.transitRoutes);
    _mapRotation = session.viewpoint?.rotation ?? 0;
    _currentScale = session.viewpoint?.targetScale ?? 24000;
    initializeStartupVisibility();
    _fetchConfigThenInit();
    _loadRecentSearches();
    _focusNode.addListener(_onFocusChanged);
    _fromFocusNode.addListener(_onFromFocusChanged);
    _toFocusNode.addListener(_onToFocusChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_mapGalleryMode) return;
    observeStartupNavigation(Provider.of<BottomNavigationBarProvider>(context));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (!isMapInitializationLive) return;
    if (state != AppLifecycleState.resumed) {
      _suspendLayerRefresh();
      unawaited(_stopOwnedLocationSource(_locationDataSource));
    } else {
      if (_canRunMapWork && !_mapCreated) unawaited(_fetchConfigThenInit());
      if (canUseMapController) {
        _applyRuntimeControls();
        observeInitialMap(retryFailed: isStartupRetryPending);
        unawaited(_startLocationDisplay());
        for (final key in _layerVisible.keys.where((key) => _layerVisible[key] == true)) {
          final entry = _config?.layers[key];
          if (entry != null) _configureLayerRefresh(key, entry);
        }
      }
    }
  }

  @override
  bool get isStartupWaitLive => isMapInitializationLive;

  @override
  bool get isStartupWaitReady => _initialMapReady;

  @override
  bool get hasStartupWaitError => _startupError != null;

  @override
  void onStartupWaitTimedOut() => reportInitialMapTimeout();

  @override
  bool get isMapInitializationLive => mounted && !_isDisposed;

  bool get _canRunMapWork =>
      isMapInitializationLive &&
      !_isLeavingScreen &&
      _controls.mapEnabled &&
      _startupNavigation?.currentIndex == NavigatorConstants.MAP_TAB &&
      _startupLifecycleState == AppLifecycleState.resumed;

  @override
  bool get canUseMapController => _canRunMapWork && _mapAttached;

  @override
  bool get isMapConstructionAllowed => _canRunMapWork;

  @override
  bool get hasMapStartupError => _startupError != null;

  @override
  bool get isMapStartupLoading => _mapGalleryMode ? _galleryLoading : !_initialMapReady || isStartupRetryPending;

  @override
  bool get isStartupRetryMapCreated => _mapCreated;

  @override
  Future<void> initializeStartupRetryMap() => _fetchConfigThenInit();

  @override
  void attachStartupRetryMap() => _attachMapIfReady();

  @override
  void onStartupRetryChanged() {
    if (!isMapInitializationLive) return;
    setState(() {});
    notifyStartupWaitStateChanged();
  }

  @override
  bool get isInitialMapLive => _canRunMapWork;

  @override
  bool get isInitialMapAttached => mapAttachmentComplete;

  @override
  List<Loadable> get requiredInitialMapResources => [
    _map,
    _basemaps[BasemapType.defaultMap]!,
    ...requiredInitialMapLayers,
  ];

  @override
  List<Loadable> get requiredInitialMapLayers => _basemaps[BasemapType.defaultMap]!.baseLayers.toList();

  @override
  LoadStatus initialResourceLoadStatus(Loadable resource) => resource.loadStatus;

  @override
  Object? initialResourceLoadError(Loadable resource) => resource.loadError;

  @override
  Future<void> loadInitialMapResource(Loadable resource) => loadOwnedMapResource(resource);

  @override
  Future<void> retryInitialMapResource(Loadable resource) => loadOwnedMapResource(resource, retry: true);

  @override
  bool get isMapLifecycleLive => _canRunMapWork;

  @override
  LoadStatus ownedMapResourceStatus(Loadable resource) => resource.loadStatus;

  @override
  Future<void> startOwnedMapResourceLoad(Loadable resource, {required bool retry}) =>
      retry ? resource.retryLoad() : resource.load();

  @override
  void cancelOwnedMapResource(Loadable resource) => resource.cancelLoad();

  @override
  Future<void> startMapLocationSource(SystemLocationDataSource source) =>
      _controls.locationTrackingEnabled ? source.start() : Future.value();

  @override
  Future<void> stopMapLocationSource(SystemLocationDataSource source) => source.stop();

  @override
  void logMapCleanupFailure(Object error) => debugPrint('Map cleanup: $error');

  void _trackLayer(Layer layer) {
    trackOwnedMapResource(layer);
    if (layer is FeatureLayer && layer.featureTable != null) trackOwnedMapResource(layer.featureTable!);
    if (layer is GroupLayer) {
      for (final child in layer.layers) {
        _trackLayer(child);
      }
    }
  }

  void _trackBasemap(Basemap basemap) {
    trackOwnedMapResource(basemap);
    for (final layer in [...basemap.baseLayers, ...basemap.referenceLayers]) {
      _trackLayer(layer);
    }
  }

  @override
  DrawStatus get initialMapDrawStatus => _mapViewController.drawStatus;

  @override
  Object? get initialMapGeoModelError => _mapViewController.geoModelError;

  @override
  EsriMapInitialLayerState? initialLayerViewState(Loadable layer) {
    final state = _mapViewController.getLayerViewState(layer as Layer);
    return state == null ? null : EsriMapInitialLayerState(status: state.status, error: state.error);
  }

  @override
  void onInitialMapChanged() {
    if (!isMapInitializationLive) return;
    setState(() {});
    notifyStartupRetryStateChanged();
    notifyStartupWaitStateChanged();
    if (_startupError != null) {
      _leaveForFallback(_startupError!);
      return;
    }
    if (canPerformMapActions && !_sessionRestorationStarted) {
      LaunchDiagnostics.mark('Initial map drawing ready');
      unawaited(_restoreSession());
    }
  }

  @override
  bool get isOptionalMapLive => _canRunMapWork;
  @override
  bool get isOptionalMapReady => _initialMapReady;
  @override
  bool get optionalBasemapsEnabled => FeatureFlags.MAP_ALTERNATE_BASEMAPS_ENABLED && _controls.alternateBasemapsEnabled;
  @override
  bool get optionalOperationalLayersEnabled =>
      FeatureFlags.MAP_OPERATIONAL_LAYERS_ENABLED && _controls.operationalLayersEnabled;
  @override
  bool isOptionalLayerEnabled(String key) =>
      _controls.layerEnabled(key) &&
      switch (key) {
        'tritonTransit' => FeatureFlags.TRANSIT_OPERATIONAL_LAYER_ENABLED,
        'campusDistricts' => FeatureFlags.DISTRICTS_OPERATIONAL_LAYER_ENABLED,
        'construction' => FeatureFlags.CONSTRUCTION_OPERATIONAL_LAYER_ENABLED,
        _ => true,
      };
  @override
  Map<BasemapType, Basemap> get optionalBasemapCache => _basemaps;
  @override
  Map<String, List<Layer?>> get optionalLayerCache => _layerInstances;
  @override
  BasemapType get selectedOptionalBasemap => _currentBasemapType;
  @override
  bool isOptionalLayerSelected(String key) => _layerVisible[key] == true;
  @override
  void releaseOptionalBasemap(Basemap basemap) {
    for (final resource in <Loadable>[basemap, ...basemap.baseLayers, ...basemap.referenceLayers]) {
      if (resource.loadStatus == LoadStatus.loading) resource.cancelLoad();
      _ownedMapResources.remove(resource);
    }
  }

  @override
  void detachOptionalLayer(Layer layer) {
    _setLayerRefreshInterval(layer, 0);
    if (canUseMapController) _map.operationalLayers.remove(layer);
    if (layer.loadStatus == LoadStatus.loading) layer.cancelLoad();
    _ownedMapResources.remove(layer);
  }

  @override
  Future<Basemap> constructOptionalBasemap(BasemapType type) => Future.sync(() => createInitialBasemap(type, _config!));
  @override
  Future<List<Layer?>> constructOptionalLayers(String key) => _buildLayerInstances(key, _config!.layers[key]!);
  @override
  LoadStatus optionalBasemapLoadStatus(Basemap basemap) {
    if (basemap.loadStatus != LoadStatus.loaded) return basemap.loadStatus;
    for (final layer in [...basemap.baseLayers, ...basemap.referenceLayers]) {
      if (layer.loadStatus != LoadStatus.loaded) return layer.loadStatus;
    }
    return LoadStatus.loaded;
  }

  @override
  LoadStatus optionalLayerLoadStatus(Layer layer) => layer.loadStatus;
  @override
  Future<void> loadOptionalBasemap(Basemap basemap) async {
    await _loadOptionalResource(basemap);
    if (!isOptionalMapLive) return;
    _trackBasemap(basemap);
    for (final layer in [...basemap.baseLayers, ...basemap.referenceLayers]) {
      if (!isOptionalMapLive) return;
      await _loadOptionalResource(layer);
    }
  }

  @override
  Future<void> loadOptionalLayer(Layer layer) => _loadOptionalResource(layer);

  Future<void> _loadOptionalResource(Loadable resource) {
    if (!isOptionalMapLive) return Future.error(StateError('Map screen is not active'));
    if (resource.loadStatus == LoadStatus.loaded) return Future.value();
    return loadOwnedMapResource(resource, retry: resource.loadStatus == LoadStatus.failedToLoad);
  }

  @override
  void attachOptionalLayer(Layer layer) {
    _trackLayer(layer);
    if (_map.operationalLayers.contains(layer)) return;
    layer.isVisible = false;
    _map.operationalLayers.add(layer);
  }

  @override
  void assignOptionalBasemap(BasemapType type, Basemap basemap) {
    _trackBasemap(basemap);
    _map.basemap = basemap;
    setState(() => _currentBasemapType = type);
  }

  @override
  void onOptionalMapFailure(String key, Object error, {required bool userInitiated}) {
    debugPrint('Optional map resource $key failed: $error');
    if (!isMapInitializationLive || !userInitiated) return;
    final type = basemapTypeFromKey(key);
    final label =
        _config?.layers[key]?.label ?? _config?.basemaps[basemapKey(type ?? BasemapType.defaultMap)]?.label ?? key;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Unable to load $label. Try again.')));
  }

  @override
  void onInitialMapFailure(Object error) => debugPrint('Map startup failed: $error');

  @override
  void onInitialMapWarning(Loadable layer, Object? error) => debugPrint('Map base layer warning: $error');

  @override
  Future<EsriMapConfig> fetchMapConfiguration() => EsriMapConfigService.instance.fetch();

  @override
  Basemap createInitialBasemap(BasemapType type, EsriMapConfig config) {
    final basemap = buildBasemap(type, config, trackResource: trackOwnedMapResource);
    _trackBasemap(basemap);
    return basemap;
  }

  @override
  ArcGISMap createInitialMap(Basemap basemap) {
    final map = ArcGISMap.withBasemap(basemap);
    trackOwnedMapResource(map);
    return map;
  }

  @override
  void onMapInitializationStarted() {
    clearInitialMapFeedback();
    notifyStartupWaitStateChanged();
  }

  @override
  void onMapConfigurationReceived(EsriMapConfig config) {
    LaunchDiagnostics.mark('Map configuration ready');
    setState(() => _config = config);
  }

  @override
  void onMapInitializationFailed(Object error) {
    debugPrint('Config fetch failed: $error');
    reportInitialMapFailure(error);
  }

  @override
  void onMapInitializationSucceeded() => _fetchAllPoiClasses();

  /// Configures the campus viewpoint and existing zoom/extent limits.
  @override
  void configureInitialMap(ArcGISMap map) {
    map.maxScale = 38.4; // Limit zoom in to scale 1:38.4 (~23.88 max zoom level)
    map.minScale = 70000000.0; // Limit zoom out to scale 1:70000000.0 (~3.08 min zoom level)
    map.maxExtent = Envelope.fromXY(
      xMin: -180.0,
      yMin: -55.0,
      xMax: 180.0,
      yMax: 55.0,
      spatialReference: SpatialReference.wgs84,
    );
    map.initialViewpoint =
        widget.session.viewpoint ??
        Viewpoint.fromCenter(
          ArcGISPoint(x: -117.2340, y: 32.8801, spatialReference: SpatialReference.wgs84),
          scale: 24000,
        );
  }

  @override
  void installMapAuthentication() => _setupAgeAuthChallengeHandler();

  @override
  void assignMapToView(ArcGISMap map) {
    trackOwnedMapResource(map);
    _trackBasemap(map.basemap!);
    _mapViewController.arcGISMap = map;
  }

  @override
  void onMapAttachmentFailed(Object error) {
    debugPrint('Map attachment failed: $error');
    reportInitialMapFailure(error);
  }

  void _leaveForFallback(String message) {
    if (_isLeavingScreen || !isMapInitializationLive) return;
    _isLeavingScreen = true;
    LaunchDiagnostics.mark('Map fallback requested');
    widget.onFailure(message);
  }

  /// Configures the existing controller, overlays, and location display.
  @override
  void configureMapView() {
    _mapViewController.selectionProperties = SelectionProperties(color: const Color(0xFF34C759));
    _mapViewController.interactionOptions.rotateEnabled = true;

    final isGraphicsOverlayMissing = !_mapViewController.graphicsOverlays.contains(_graphicsOverlay);
    if (isGraphicsOverlayMissing) _mapViewController.graphicsOverlays.add(_graphicsOverlay);
    final isRouteOverlayMissing = !_mapViewController.graphicsOverlays.contains(_routeGraphicsOverlay);
    if (isRouteOverlayMissing) _mapViewController.graphicsOverlays.add(_routeGraphicsOverlay);
    final isPoiOverlayMissing = !_mapViewController.graphicsOverlays.contains(_poiGraphicsOverlay);
    if (isPoiOverlayMissing) _mapViewController.graphicsOverlays.add(_poiGraphicsOverlay);
    _graphicsOverlay.minScale = 100000;
    _poiGraphicsOverlay.minScale = 100000;

    // Configure location display settings
    adoptOwnedLocationSource(_locationDataSource);
    _mapViewController.locationDisplay.dataSource = _locationDataSource;
    _mapViewController.locationDisplay.autoPanMode = LocationDisplayAutoPanMode.off;
    _mapViewController.locationDisplay.showLocation = _controls.locationTrackingEnabled;
  }

  @override
  void registerMapListeners(void Function(StreamSubscription<dynamic>) track) {
    track(
      _mapViewController.locationDisplay.onLocationChanged.listen((event) {
        if (!canUseMapController || !_controls.locationTrackingEnabled) return;
        final pos = event.position;
        final wgs = GeometryEngine.project(pos, outputSpatialReference: SpatialReference.wgs84) as ArcGISPoint?;
        final isValidWgs = wgs != null && !wgs.x.isNaN && !wgs.y.isNaN;
        if (isValidWgs) {
          _locationCacheWriter.add(wgs.y, wgs.x);
          _viewpointDisplay.notifyLocationChanged();
        }
      }),
    );

    // Track map heading rotation and zoom level changes
    DateTime? lastUpdateTime;

    track(
      _mapViewController.onViewpointChanged.listen((_) {
        if (!canUseMapController) return;
        final now = DateTime.now();
        var isRecentUpdate = lastUpdateTime != null && now.difference(lastUpdateTime!).inMilliseconds < 32;
        if (isRecentUpdate) return; // Throttle to ~30 FPS to prevent heavy jitter
        lastUpdateTime = now;

        final vp = _mapViewController.getCurrentViewpoint(ViewpointType.centerAndScale);
        final isVpValid = vp != null && mounted;
        if (isVpValid) {
          final scale = vp.targetScale;
          widget.session.viewpoint = vp;

          final center = vp.targetGeometry;
          _viewpointDisplay.update(
            rotation: vp.rotation,
            scale: scale,
            center: center is ArcGISPoint ? (center.x, center.y) : null,
          );
          final shouldResetVP = !_ignoreViewpointReset && (_isLocationActive || _isRecenterActive);
          if (shouldResetVP) {
            setState(() {
              _isLocationActive = false;
              _isRecenterActive = false;
            });
          }
        }
      }),
    );

    void updateStartup() {
      if (!canUseMapController) return;
      if (_initialMapReady && _mapViewController.geoModelError != null) {
        _leaveForFallback('Map could not display. Search is still available below.');
        return;
      }
      pruneOwnedMapResources();
      notifyInitialMapStateChanged();
    }

    track(_mapViewController.onDrawStatusChanged.listen((_) => updateStartup()));
    track(_mapViewController.onGeoModelErrorChanged.listen((_) => updateStartup()));
    track(_mapViewController.onLayerViewStateChanged.listen((_) => updateStartup()));
  }

  @override
  void onMapAttached() {
    _applyRuntimeControls();
    observeInitialMap(retryFailed: isStartupRetryPending);
    _startLocationDisplay();
  }

  /// Sets authentication manager challenge handler for Enterprise token retrieval.
  void _setupAgeAuthChallengeHandler() {
    ArcGISEnvironment.authenticationManager.arcGISAuthenticationChallengeHandler = AgeAuthChallengeHandler(
      EsriMapConfigService.instance.tokensUrl,
    );
  }

  @override
  void dispose() {
    EsriMapConfigService.instance.removeListener(_applyRuntimeControls);
    _saveSession();
    _disposeTransitSwatches();
    _isDisposed = true;
    disposeStartupRetry();
    disposeStartupVisibility();
    disposeMapAttachment();
    disposeMapLifecycle();
    _searchDebounce?.cancel();
    _categorySheetController.dispose();
    _poiSheetController.dispose();
    _detailSheetMinimized.dispose();
    _searchController.dispose();
    _fromController.dispose();
    _toController.dispose();
    _fromFocusNode.dispose();
    _toFocusNode.dispose();
    _focusNode.dispose();
    _suspendLayerRefresh();
    _locationCacheWriter.dispose();
    _viewpointDisplay.dispose();
    super.dispose();
  }

  bool _sessionRestorationStarted = false;
  bool _sessionRestorationFinished = false;

  void _applyRuntimeControls() {
    final controls = EsriMapConfigService.instance.runtimeControls;
    if ((_controls.sameAs(controls) && !_controlsPendingApplication) || !isMapInitializationLive) return;
    _controls = controls;
    if (!canUseMapController) {
      _controlsPendingApplication = true;
      return;
    }
    _controlsPendingApplication = false;
    for (final key in {..._layerInstances.keys, ..._layerVisible.keys, ..._layerLoading.keys}) {
      if (isOptionalLayerEnabled(key)) continue;
      _layerVisible[key] = false;
      _mapPointLoadIds[key] = (_mapPointLoadIds[key] ?? 0) + 1;
      _mapPointResults.remove(key);
      if (_activeMapPointLayerKey == key) {
        _activeMapPointLayerKey = null;
        _showPoiSheet = false;
      }
      releaseOptionalLayers(key);
      if (key == 'tritonTransit') _disposeTransitSwatches();
    }
    if (!optionalBasemapsEnabled && _currentBasemapType != BasemapType.defaultMap) {
      _map.basemap = _basemaps[BasemapType.defaultMap];
      _currentBasemapType = BasemapType.defaultMap;
    }
    evictUnusedOptionalResources();
    _plotMapPointResults();
    _mapViewController.locationDisplay.showLocation = controls.locationTrackingEnabled;
    if (!controls.locationTrackingEnabled) unawaited(_stopOwnedLocationSource(_locationDataSource));
    setState(() {});
  }

  void _disposeTransitSwatches() {
    _legendGeneration++;
    for (final image in _transitLegendSwatches.values.toSet()) {
      image.dispose();
    }
    _transitLegendSwatches.clear();
    _transitLegend.clear();
    _transitRouteLayers.clear();
    _isTransitLegendLoading = false;
  }

  @override
  void didHaveMemoryPressure() {
    if (!canUseMapController) return;
    evictUnusedOptionalResources();
    final protected = <Loadable>{...requiredInitialMapResources};
    for (final layer in _map.operationalLayers.where((layer) => layer.isVisible)) {
      protected.add(layer);
    }
    for (final resource in _ownedMapLoads.keys.toList()) {
      if (protected.contains(resource)) continue;
      try {
        if (resource.loadStatus == LoadStatus.loading) resource.cancelLoad();
      } catch (error) {
        logMapCleanupFailure(error);
      }
    }
    _disposeTransitSwatches();
    PaintingBinding.instance.imageCache.clear();
    setState(() => _showTransitLegendPanel = false);
  }

  Future<void> _restoreSession() async {
    _sessionRestorationStarted = true;
    final session = widget.session;
    try {
      if (session.basemap != BasemapType.defaultMap) await selectOptionalBasemap(session.basemap);
      for (final key in session.visibleLayers.toList()) {
        if (!canPerformMapActions) return;
        if (_mapPointResults.containsKey(key)) {
          _layerVisible[key] = true;
        } else {
          await _toggleLayer(key);
        }
      }
      if (!canPerformMapActions) return;
      _plotResultsOnMap(
        session.routeGraphics.isEmpty ? prioritizeMapSelection(_mappedResults, _selectedResult) : _mappedResults,
      );
      _plotMapPointResults();
      if (!_isRouting && _routeGraphicsOverlay.graphics.isEmpty) {
        for (final graphic in session.routeGraphics) {
          _routeGraphicsOverlay.graphics.add(Graphic(geometry: graphic.geometry, symbol: graphic.symbol));
        }
      }
      _sessionRestorationFinished = true;
      setState(() {});
    } catch (error) {
      if (isMapInitializationLive) debugPrint('Map session restoration failed: $error');
    }
  }

  void _saveSession() {
    final session = widget.session;
    if (_sessionRestorationFinished) {
      session.basemap = _currentBasemapType;
      session.visibleLayers
        ..clear()
        ..addAll(_layerVisible.entries.where((entry) => entry.value).map((entry) => entry.key));
    }
    session.query = _searchController.text;
    session.searchResults = _searchResults.toList();
    session.mappedResults = _mappedResults.toList();
    session.categoryResults = _allCategoryResults.toList();
    session.selectedResult = _selectedResult;
    session.category = _activeCategory;
    session.showResults = _showResults;
    session.showCategoryList = _showCategoryList;
    session.mapPointResults
      ..clear()
      ..addAll(_mapPointResults);
    session.activeMapPointLayer = _activeMapPointLayerKey;
    session.showPoiSheet = _showPoiSheet;
    session.mapPointsSuppressed = _mapPointsSuppressed;
    session.fromText = _fromController.text;
    session.toText = _toController.text;
    session.fromLatLng = _fromLatLng;
    session.routeDestination = _routeDestination;
    session.travelMode = _travelMode;
    session.showRouteFields = _showRouteFields;
    session.activeRouteField = _activeRouteField;
    session.hasRoute = _hasRoute;
    session.routeFailed = _routeFailed;
    session.routePending = _isRouting;
    session.routeMinutes = _routeTravelTimeMinutes;
    session.maneuvers = _routeManeuvers.toList();
    session.transitRoutes = Map.of(_transitRouteVisibility);
    if (_isRouting || (!_hasRoute && !_routeFailed)) {
      session.routeGraphics.clear();
    } else if (_routeGraphicsOverlay.graphics.isNotEmpty) {
      session.routeGraphics = _routeGraphicsOverlay.graphics
          .map((graphic) => (geometry: graphic.geometry, symbol: graphic.symbol))
          .toList();
    }
  }

  // ---------------------------------------------------------------------------
  // Location & Basemaps Helpers
  // ---------------------------------------------------------------------------
  bool _isStartingLocationDataSource = false;

  /// Starts the device location data source.
  Future<void> _startLocationDisplay() async {
    if (!canUseMapController) return;
    if (!FeatureFlags.MAP_LOCATION_TRACKING_ENABLED || !_controls.locationTrackingEnabled) return;
    if (_isStartingLocationDataSource) return;
    _isStartingLocationDataSource = true;

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!canUseMapController) return;
      if (!serviceEnabled) {
        debugPrint('Location services are disabled.');
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (!canUseMapController) return;
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (!canUseMapController) return;
        if (permission == LocationPermission.denied) {
          debugPrint('Location permissions are denied');
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        debugPrint('Location permissions are permanently denied');
        return;
      }

      final source = _locationDataSource;
      final stopping = _locationStopFutures[source];
      if (stopping != null) {
        await stopping;
        if (!canUseMapController || !identical(source, _locationDataSource)) return;
      }
      final start = startOwnedLocationSource(source);
      await start.timeout(const Duration(seconds: 5));
      if (!canUseMapController) return;
    } catch (e) {
      debugPrint('Location DataSource Start Error: $e');
      if (!canUseMapController) return;
      final isTimeoutOrFail = e is TimeoutException || e.toString().toLowerCase().contains('fail');
      if (isTimeoutOrFail) {
        _locationDataSource = SystemLocationDataSource();
        adoptOwnedLocationSource(_locationDataSource);
        _mapViewController.locationDisplay.dataSource = _locationDataSource;
        startOwnedLocationSource(_locationDataSource).catchError((_) {});
      }
    } finally {
      if (isMapInitializationLive) _isStartingLocationDataSource = false;
    }
  }

  /// Efficiently fetches device location falling back from fastest to slowest
  Future<(double, double)?> _getDeviceLocationEfficiently() async {
    if (!canPerformMapActions || !_controls.locationTrackingEnabled) return null;
    _startLocationDisplay();

    // 1. Try internal ArcGIS cached position first
    var gps = _getUserLatLng();
    if (gps != null) return gps;

    // 2. Try Fallback to Geolocator last known position
    try {
      final lastKnown = await Geolocator.getLastKnownPosition();
      if (!canPerformMapActions || !_controls.locationTrackingEnabled) return null;
      if (lastKnown != null) return (lastKnown.latitude, lastKnown.longitude);
    } catch (_) {}

    // 3. Try Hive cached location
    final hiveLocation = await _loadLocationFromHive();
    if (!canPerformMapActions || !_controls.locationTrackingEnabled) return null;
    if (hiveLocation != null) return hiveLocation;

    // 4. Fallback to a fresh fetch
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(timeLimit: Duration(seconds: 5)),
      );
      if (!canPerformMapActions || !_controls.locationTrackingEnabled) return null;
      return (pos.latitude, pos.longitude);
    } catch (_) {}

    return null;
  }

  /// Switches active basemap without resetting viewpoint frame.
  void _switchBasemap(BasemapType newType) {
    if (!canPerformMapActions) return;
    unawaited(selectOptionalBasemap(newType));
  }

  /// Switches between 2D map view and 3D portal scene views.
  void _setSceneMode(String key) {
    if (!canPerformMapActions) return;
    if (key != 'default' && (!FeatureFlags.MAP_SCENES_ENABLED || !_controls.scenesEnabled)) return;
    if (key == 'building3d' && !FeatureFlags.THREE_DIMENSIONAL_SCENE_ENABLED) return;
    if (key == 'droneView' && !FeatureFlags.DRONE_VIEW_SCENE_ENABLED) return;
    final isSameMode = key == _sceneMode;
    if (isSameMode) return;
    setState(() {
      _sceneMode = key;
      final isNotDefault = key != 'default';
      if (isNotDefault) {
        _showLayersPanel = false;
        _showTransitLegendPanel = false;
        _showMapPointLayerPanel = false;
      }
      final isConfigNull = _config == null;
      if (isConfigNull) return;

      final scene = _config!.scenes[key];
      final isInvalidScene = scene == null || scene.type != 'scene';
      if (isInvalidScene) return;

      final portalUrl = scene.portalKey != null ? _config!.portals[scene.portalKey!] : null;
      final isMissingPortalItem = portalUrl == null || scene.itemId == null;
      if (isMissingPortalItem) return;

      final isBuilding3DMode = key == 'building3d' && _scene3DWidget == null;
      final isDroneViewMode = key == 'droneView' && _sceneDroneWidget == null;

      if (isBuilding3DMode) {
        _scene3DWidget = EsriSceneWidget(
          key: _scene3DKey,
          portalUri: portalUrl,
          itemId: scene.itemId!,
          onHeadingChanged: (h) => performMapAction(
            () => setState(() {
              _mapRotation = h;
              final shouldResetVP3D = !_ignoreViewpointReset && (_isLocationActive || _isRecenterActive);
              if (shouldResetVP3D) {
                _isLocationActive = false;
                _isRecenterActive = false;
              }
            }),
          ),
        );
      } else if (isDroneViewMode) {
        _sceneDroneWidget = EsriSceneWidget(
          key: _sceneDroneKey,
          portalUri: portalUrl,
          itemId: scene.itemId!,
          onHeadingChanged: (h) => performMapAction(
            () => setState(() {
              _mapRotation = h;
              final shouldResetVPDrone = !_ignoreViewpointReset && (_isLocationActive || _isRecenterActive);
              if (shouldResetVPDrone) {
                _isLocationActive = false;
                _isRecenterActive = false;
              }
            }),
          ),
        );
      }
    });
  }

  /// Toggles visibility of operational layers configured in map settings.
  Future<void> _toggleLayer(String key) async {
    if (!canPerformMapActions) return;
    if (!optionalOperationalLayersEnabled || !isOptionalLayerEnabled(key) || _layerLoading[key] == true) return;
    final entry = _config?.layers[key];
    final isEntryNull = entry == null;
    if (isEntryNull) return;

    if (entry.isMapPointDetail) {
      await _toggleMapPointDetail(key);
      return;
    }

    final isAlreadyVisible = _layerVisible[key] == true;
    if (isAlreadyVisible) {
      releaseOptionalLayers(key);
      if (key == 'tritonTransit') _disposeTransitSwatches();

      setState(() {
        _layerVisible[key] = false;
        if (key == 'tritonTransit') _showTransitLegendPanel = false;
      });
      return;
    }

    setState(() => _layerLoading[key] = true);

    try {
      final instances = await ensureOptionalLayers(key);
      if (!canPerformMapActions) return;
      for (final layer in instances) {
        layer.isVisible = true;
      }
      _applyLayerSpecialCases(key, instances);
      _configureLayerRefresh(key, entry);
      if (key == 'tritonTransit') _fetchTransitLegendInfos(instances);
      setState(() => _layerVisible[key] = true);
    } catch (error) {
      if (isMapInitializationLive) onOptionalMapFailure(key, error, userInitiated: true);
    } finally {
      if (isMapInitializationLive) setState(() => _layerLoading[key] = false);
    }
  }

  Future<void> _toggleMapPointDetail(String key) async {
    if (!canPerformMapActions) return;
    if (_layerLoading[key] == true) return;
    if (_layerVisible[key] == true) {
      _turnOffMapPointDetail(key);
      return;
    }

    final source = _config?.layers[key]?.dataSource;
    if (source == null) return;

    final loadId = (_mapPointLoadIds[key] ?? 0) + 1;
    _mapPointLoadIds[key] = loadId;
    setState(() => _layerLoading[key] = true);

    try {
      final results = await EsriMapSearchService.loadMapPointResults(source);
      if (!canPerformMapActions || _mapPointLoadIds[key] != loadId) return;

      setState(() {
        _mapPointResults[key] = results;
        if (results.isNotEmpty) {
          _activeMapPointLayerKey = key;
          _showMapPointLayerPanel = false;
        }
        _layerVisible[key] = results.isNotEmpty;
        _layerLoading[key] = false;
      });
      _plotMapPointResults();
      if (!_mapPointsSuppressed) _zoomToResults(results);

      final hint = _config?.layers[key]?.hint?.trim();
      if (!_mapPointsSuppressed && results.isNotEmpty && hint != null && hint.isNotEmpty) {
        AppSnackBar.show(context, hint);
      }
    } catch (error) {
      debugPrint('Failed to load map point detail $key: $error');
      if (!canPerformMapActions || _mapPointLoadIds[key] != loadId) return;
      setState(() {
        _layerVisible[key] = false;
        _layerLoading[key] = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Couldn't load ${_config?.layers[key]?.label ?? key}.")));
    }
  }

  void _turnOffMapPointDetail(String key) {
    _mapPointLoadIds[key] = (_mapPointLoadIds[key] ?? 0) + 1;
    final wasSelected = _mapPointResults[key]?.contains(_selectedResult) ?? false;
    if (_activeMapPointLayerKey == key) _closePoiSheet();

    setState(() {
      _mapPointResults.remove(key);
      _layerVisible[key] = false;
      _layerLoading[key] = false;
      final remaining = _mapPointResults.keys.where((candidate) => _layerVisible[candidate] == true).toList();
      if (_activeMapPointLayerKey == key) {
        _activeMapPointLayerKey = remaining.isEmpty ? null : remaining.last;
      }
      if (wasSelected) _selectedResult = null;
    });
    _plotMapPointResults();
  }

  void _toggleTransitRoute(String routeName, bool isVisible) {
    if (!canPerformMapActions) return;
    setState(() {
      _transitRouteVisibility[routeName] = isVisible;
    });
    _applyTransitRouteVisibility(routeName, isVisible);
  }

  void _applyTransitRouteVisibility(String routeName, bool isVisible) {
    final layers = _transitRouteLayers[routeName] ?? [];
    for (final layer in layers) {
      final allRoutesForLayer = _transitRouteLayers.entries
          .where((e) => e.value.contains(layer))
          .map((e) => e.key)
          .toList();

      if (allRoutesForLayer.length <= 1) {
        layer.isVisible = isVisible;
      } else {
        final visibleRoutes = allRoutesForLayer.where((r) => _transitRouteVisibility[r] ?? true).toList();

        if (visibleRoutes.isEmpty) {
          layer.isVisible = false;
          try {
            layer.definitionExpression = '';
          } catch (_) {}
        } else if (visibleRoutes.length == allRoutesForLayer.length) {
          layer.isVisible = true;
          try {
            layer.definitionExpression = '';
          } catch (_) {}
        } else {
          layer.isVisible = true;
          try {
            final renderer = layer.renderer;
            if (renderer != null && renderer is UniqueValueRenderer) {
              final fieldNames = renderer.fieldNames;
              if (fieldNames.isNotEmpty) {
                final fieldName = fieldNames.first;
                final visibleValues = <String>[];

                for (final uv in renderer.uniqueValues) {
                  String name = uv.label.trim();
                  name = name.replaceAll('Institute of', 'Institution of');
                  var isRouteVisible = visibleRoutes.contains(name);
                  var hasUvValues = uv.values.isNotEmpty;
                  if (isRouteVisible && hasUvValues) {
                    final val = uv.values.first;
                    if (val is String) {
                      visibleValues.add("'$val'");
                    } else {
                      visibleValues.add("$val");
                    }
                  }
                }

                var hasVisibleValues = visibleValues.isNotEmpty;
                if (hasVisibleValues) layer.definitionExpression = "$fieldName IN (${visibleValues.join(',')})";
              }
            }
          } catch (e) {
            debugPrint('Failed to set definitionExpression: $e');
          }
        }
      }
    }
  }

  Future<void> _fetchTransitLegendInfos(List<Layer?> instances) async {
    if (!canPerformMapActions) return;
    if (_transitLegend.isNotEmpty) return;
    if (mounted) setState(() => _isTransitLegendLoading = true);
    final generation = _legendGeneration;
    bool isCurrent() => canPerformMapActions && generation == _legendGeneration;
    final swatches = <String, ui.Image>{};
    var adoptedSwatches = false;

    try {
      final uniqueInfosMap = <String, LegendInfo>{};
      final routeLayers = <String, List<dynamic>>{};

      Future<void> processContent(dynamic content) async {
        if (!isCurrent()) return;
        if (content is Loadable) {
          try {
            await loadOwnedMapResource(content as Loadable);
          } catch (_) {}
        }
        if (!isCurrent()) return;

        bool processedSublayers = false;

        var isGroupLayerWithLayers = content is GroupLayer && content.layers.isNotEmpty;
        var isMapImageLayerWithSublayers = content is ArcGISMapImageLayer && content.mapImageSublayers.isNotEmpty;
        var isArcGISSublayerWithSublayers = content is ArcGISSublayer && content.sublayers.isNotEmpty;
        var isLayerContentWithSublayers = content is LayerContent && content.subLayerContents.isNotEmpty;

        if (isGroupLayerWithLayers) {
          for (final sub in content.layers) {
            await processContent(sub);
          }
          processedSublayers = true;
        } else if (isMapImageLayerWithSublayers) {
          for (final sub in content.mapImageSublayers) {
            await processContent(sub);
          }
          processedSublayers = true;
        } else if (isArcGISSublayerWithSublayers) {
          for (final sub in content.sublayers) {
            await processContent(sub);
          }
          processedSublayers = true;
        } else if (isLayerContentWithSublayers) {
          for (final sub in content.subLayerContents) {
            await processContent(sub);
          }
          processedSublayers = true;
        }

        if (!processedSublayers && content is LayerContent) {
          try {
            final layerInfos = await content.fetchLegendInfos();
            if (!isCurrent()) return;
            for (final info in layerInfos) {
              String name = info.name.trim();
              if (name.isEmpty) continue;
              name = name.replaceAll('Institute of', 'Institution of');
              uniqueInfosMap[name] = info;
              routeLayers.putIfAbsent(name, () => []).add(content);
            }
          } catch (e) {
            debugPrint('Failed to fetch legend info for sub-content: $e');
          }
        }
      }

      for (final layer in instances.whereType<Layer>()) {
        await processContent(layer);
        if (!isCurrent()) return;
      }

      final uniqueInfos = uniqueInfosMap.values.toList();

      for (final info in uniqueInfos) {
        if (!isCurrent()) return;
        final swatchImage = await info.symbol?.createSwatch(screenScale: 2.0);
        if (!isCurrent()) return;
        if (swatchImage != null) {
          final image = await swatchImage.toImage();
          if (!isCurrent()) {
            image.dispose();
            return;
          }
          swatches[info.name] = image;
        }
      }

      if (isCurrent()) {
        for (final image in _transitLegendSwatches.values.toSet()) {
          image.dispose();
        }
        setState(() {
          _transitLegend = uniqueInfos.where((info) => swatches.containsKey(info.name)).toList();
          _transitLegendSwatches = swatches;
          _transitRouteLayers = routeLayers;
          _transitRouteVisibility = {
            for (var info in _transitLegend) info.name: _transitRouteVisibility[info.name] ?? true,
          };
        });
        adoptedSwatches = true;
        for (final entry in _transitRouteVisibility.entries) {
          if (!entry.value) _applyTransitRouteVisibility(entry.key, false);
        }
      }
    } catch (e) {
      debugPrint('Failed to fetch transit legend: $e');
    } finally {
      if (!adoptedSwatches) {
        for (final image in swatches.values.toSet()) {
          image.dispose();
        }
      }
      if (isCurrent()) setState(() => _isTransitLegendLoading = false);
    }
  }

  Future<List<Layer?>> _buildLayerInstances(String key, LayerEntry entry) async {
    final optionalEpoch = _optionalResourceEpoch;
    if (!canUseMapController) return [];
    // Intercept specific layers to forcefully inject vector sublayers, bypassing
    // the remote backend config which still requests slow MapImageLayers.
    if (key == 'campusDistricts')
      return [
        FeatureLayer.withFeatureTable(
          ServiceFeatureTable.withUri(
            Uri.parse(
              'https://admin-enterprise-gis.ucsd.edu/server/rest/services/AdministrationServices/Areas_and_Boundaries/MapServer/4',
            ),
          ),
        ),
      ];
    if (key == 'construction') {
      return [
        FeatureLayer.withFeatureTable(
          ServiceFeatureTable.withUri(
            Uri.parse(
              'https://admin-enterprise-gis.ucsd.edu/server/rest/services/Construction/Construction_Alert_Approved/MapServer/2',
            ),
          ),
        ),
        FeatureLayer.withFeatureTable(
          ServiceFeatureTable.withUri(
            Uri.parse(
              'https://admin-enterprise-gis.ucsd.edu/server/rest/services/Construction/Construction_Alert_Approved/MapServer/1',
            ),
          ),
        ),
        FeatureLayer.withFeatureTable(
          ServiceFeatureTable.withUri(
            Uri.parse(
              'https://admin-enterprise-gis.ucsd.edu/server/rest/services/Construction/Construction_Alert_Approved/MapServer/0',
            ),
          ),
        ),
      ];
    }

    var isPortalItem = entry.source == 'portalItem' && entry.portalKey != null && entry.itemId != null;
    if (isPortalItem) {
      final portalUrl = _config?.portals[entry.portalKey!];
      if (portalUrl != null) {
        final portalItem = PortalItem.withPortalAndItemId(portal: Portal(Uri.parse(portalUrl)), itemId: entry.itemId!);
        return await buildOwnedPortalLayers<Layer>(
          shouldContinue: () => _canRunMapWork && optionalEpoch == _optionalResourceEpoch,
          portalItem: portalItem,
          isWebMap: (item) => (item as PortalItem).type == PortalItemType.webMap,
          createMap: (item) => ArcGISMap.withItem(item as PortalItem),
          detachLayers: (resource) {
            final map = resource as ArcGISMap;
            final layers = map.operationalLayers.toList();
            map.operationalLayers.clear();
            return layers;
          },
          createLayer: (item) => FeatureLayer.withItem(item: item as PortalItem, layerId: 0),
        );
      }
    }

    if (!canUseMapController) return [];
    var hasSub = entry.hasSublayers;
    if (hasSub) return entry.sublayers!.map(_layerFromSublayer).toList();
    return [_layerFromEntry(entry)];
  }

  Layer? _layerFromSublayer(SublayerEntry sub) {
    final isUrlSub = sub.source == 'url' && sub.url != null;
    if (isUrlSub) {
      final isVectorSource = sub.url!.contains('FeatureServer') || RegExp(r'MapServer\/\d+').hasMatch(sub.url!);
      return isVectorSource
          ? FeatureLayer.withFeatureTable(ServiceFeatureTable.withUri(Uri.parse(sub.url!)))
          : ArcGISMapImageLayer.withUri(Uri.parse(sub.url!));
    }
    return null;
  }

  Layer? _layerFromEntry(LayerEntry entry) {
    final isUrlEntry = entry.source == 'url' && entry.url != null;
    if (isUrlEntry) {
      final isVectorSource = entry.url!.contains('FeatureServer') || RegExp(r'MapServer\/\d+').hasMatch(entry.url!);
      return isVectorSource
          ? FeatureLayer.withFeatureTable(ServiceFeatureTable.withUri(Uri.parse(entry.url!)))
          : ArcGISMapImageLayer.withUri(Uri.parse(entry.url!));
    }
    return null;
  }

  void _applyLayerSpecialCases(String key, List<Layer?> instances) {
    for (final layer in instances.whereType<FeatureLayer>()) {
      if (layer.minScale == 0) layer.minScale = 100000;
      for (final label in layer.labelDefinitions) {
        if (label.minScale == 0) label.minScale = 5000;
      }
    }
    final isCampusDistricts =
        key == 'campusDistricts' && instances.isNotEmpty && instances.first is ArcGISMapImageLayer;
    if (isCampusDistricts) {
      final imageLayer = instances.first as ArcGISMapImageLayer;
      for (final sub in imageLayer.mapImageSublayers) {
        final isSublayerFour = sub.id == 4;
        sub.isVisible = isSublayerFour;
      }
    }
  }

  void _setLayerRefreshInterval(Layer layer, int seconds) {
    final milliseconds = math.max(0, seconds) * 1000;
    if (layer is FeatureLayer) layer.refreshInterval = milliseconds;
    if (layer is ArcGISMapImageLayer) layer.refreshInterval = milliseconds;
    if (layer is GroupLayer) {
      for (final child in layer.layers) {
        _setLayerRefreshInterval(child, seconds);
      }
    }
  }

  void _suspendLayerRefresh() {
    for (final instances in _layerInstances.values) {
      for (final layer in instances.whereType<Layer>()) {
        _setLayerRefreshInterval(layer, 0);
      }
    }
  }

  void _configureLayerRefresh(String key, LayerEntry entry) {
    if (!canPerformMapActions) return;
    final instances = _layerInstances[key] ?? [];
    for (var i = 0; i < instances.length; i++) {
      final layer = instances[i];
      if (layer == null) continue;
      final subs = entry.sublayers;
      final seconds = subs != null && i < subs.length ? subs[i].refreshInterval : entry.refreshInterval;
      _setLayerRefreshInterval(layer, seconds);
    }
  }

  // ---------------------------------------------------------------------------
  // Search & Recent History Operations
  // ---------------------------------------------------------------------------

  Future<void> _loadRecentSearches() async {
    await EsriMapSearchService.loadCachedBuildings();
    final searches = await EsriMapSearchService.loadRecentSearches();
    if (mounted) setState(() => _recentSearches = searches);
  }

  void _addToRecentSearches(MapSearchResult result) {
    _recentSearches.removeWhere((r) => r.name == result.name && r.source == result.source);
    _recentSearches.insert(0, result);
    final isExceedingMax = _recentSearches.length > EsriMapSearchService.MAX_RECENT_SEARCHES;
    if (isExceedingMax) _recentSearches = _recentSearches.sublist(0, EsriMapSearchService.MAX_RECENT_SEARCHES);
    EsriMapSearchService.saveRecentSearches(_recentSearches);
  }

  void _removeFromRecentSearches(int index) {
    if (!canPerformMapActions) return;
    setState(() => _recentSearches.removeAt(index));
    EsriMapSearchService.saveRecentSearches(_recentSearches);
  }

  void _clearRecentSearches() {
    if (!canPerformMapActions) return;
    setState(_recentSearches.clear);
    EsriMapSearchService.saveRecentSearches(_recentSearches);
  }

  Future<void> _fetchAllPoiClasses() async {
    final classes = await EsriMapSearchService.fetchAllPoiClasses();
    if (mounted) setState(() => _allPoiClasses = classes);
  }

  void _queueSearch(String query) {
    if (!canPerformMapActions) return;
    _searchDebounce?.cancel();
    final requestId = ++_searchRequestId;
    final trimmedQuery = query.trim();
    if (trimmedQuery.isEmpty) return;
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      _searchDebounce = null;
      _performSearch(trimmedQuery, requestId);
    });
  }

  void _cancelSearchDebounce() {
    _searchDebounce?.cancel();
    _searchDebounce = null;
  }

  void _cancelPendingSearch() {
    _cancelSearchDebounce();
    _prefetch.clear();
    _searchRequestId++;
  }

  /// Local, synchronous category matches for the current query.
  List<String> _localCategoryMatches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final matched = _allPoiClasses.where((c) => c.toLowerCase().contains(q)).toList();
    for (final cat in _categories) {
      final value = cat.poiClassValue;
      if (value.toLowerCase().contains(q) && !matched.contains(value)) {
        matched.insert(0, value);
      }
    }
    return matched;
  }

  /// Refreshes suggestions while typing; the map commit waits for submit.
  void _onMainQueryChanged(String text) {
    if (!canPerformMapActions) return;
    _cancelPendingSearch();
    final q = text.trim();
    if (q.isNotEmpty) {
      _searchDebounce = Timer(const Duration(milliseconds: 250), () {
        _searchDebounce = null;
        if (canPerformMapActions && _focusNode.hasFocus) _prefetch.start(q, _fetchSearchResults(q));
      });
    }
    setState(() {
      _isSearching = false;
      _showSuggestions = false;
      _matchingPoiClasses = _localCategoryMatches(text);
    });
  }

  /// Commits the typed query: plots results and closes the keyboard.
  void _submitSearch(String text) {
    if (!canPerformMapActions) return;
    final q = text.trim();
    if (q.isEmpty) return;
    _cancelSearchDebounce();
    _focusNode.unfocus();
    _suppressMapPointDetails();
    _performSearch(q, ++_searchRequestId);
  }

  Future<void> _waitForMinimumSearchLoadingTime(Stopwatch stopwatch) async {
    final remaining = _MINIMUM_SEARCH_LOADING_DURATION - stopwatch.elapsed;
    if (remaining > Duration.zero) await Future.delayed(remaining);
  }

  /// Resolves known lecture halls locally, otherwise fetches buildings and POIs.
  Future<List<MapSearchResult>> _fetchSearchResults(String query) => EsriMapSearchService.fetchSearchResults(query);

  /// Text search: queries buildings and POIs concurrently.
  Future<void> _performSearch(String query, int requestId) async {
    if (!canPerformMapActions) return;
    final loadingStopwatch = Stopwatch()..start();
    final q = query.trim().toLowerCase();
    final matched = _localCategoryMatches(query);

    final prefetch = _showRouteFields ? null : _prefetch.lookup(query);
    final readyResults = prefetch?.result;
    _prefetch.clear();
    for (final cat in _categories) {
      final matchesCat =
          (cat.poiClassValue.toLowerCase().contains(q) || cat.label.toLowerCase().contains(q)) &&
          !matched.contains(cat.poiClassValue);
      if (matchesCat) matched.insert(0, cat.poiClassValue);
    }

    setState(() {
      _isSearching = readyResults == null;
      _showResults = _showRouteFields;
      _showSuggestions = false;
      _selectedResult = null;
      _showPoiSheet = false;
      if (_showRouteFields) _matchingPoiClasses = matched;
    });

    var merged = <MapSearchResult>[];
    if (readyResults != null) {
      merged = readyResults;
    } else {
      final pending = (prefetch != null && !prefetch.failed) ? prefetch.pending : _fetchSearchResults(query);
      try {
        merged = await pending;
      } catch (e) {
        debugPrint('Search error: $e');
      }
      await _waitForMinimumSearchLoadingTime(loadingStopwatch);
    }
    final isStale = !canPerformMapActions || requestId != _searchRequestId;
    if (isStale) return;

    if (_showRouteFields) {
      setState(() {
        _searchResults = merged;
        _isSearching = false;
      });
    } else {
      final userLoc = _getUserLatLng();
      if (userLoc != null) {
        merged.sort((a, b) {
          final distA = EsriMapSearchService.distanceMeters(userLoc.$1, userLoc.$2, a.latitude, a.longitude);
          final distB = EsriMapSearchService.distanceMeters(userLoc.$1, userLoc.$2, b.latitude, b.longitude);
          return distA.compareTo(distB);
        });
      } else {
        merged.sort((a, b) => a.name.compareTo(b.name));
      }

      _plotResultsOnMap(merged);

      setState(() {
        _searchResults = [];
        _allCategoryResults = merged;
        _showCategoryList = merged.isNotEmpty;
        _showResults = false;
        _activeCategory = null;
        _isSearching = false;
      });

      final isSearchEmpty = merged.isEmpty && query.isNotEmpty;
      if (isSearchEmpty)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No locations found.')));
    }
  }

  /// Runs one Study aggregation leg, degrading to an empty list on failure so
  /// a single dead request yields partial results instead of a full error.
  Future<List<MapSearchResult>> _studyLeg(Future<List<MapSearchResult>> leg) async {
    try {
      return await leg;
    } catch (e) {
      debugPrint('Study search leg failed: $e');
      return [];
    }
  }

  /// Category search: queries matching locations and plots pins on the map.
  Future<void> _performCategorySearch(EsriSearchCategory category) async {
    if (!canPerformMapActions) return;
    _cancelPendingSearch();
    final loadingStopwatch = Stopwatch()..start();
    final requestId = _searchRequestId;
    setState(() {
      _isSearching = true;
      _showResults = false;
      _showSuggestions = false;
      _matchingPoiClasses = [];
      _selectedResult = null;
      _showCategoryList = false;
      _showPoiSheet = false;
      _activeCategory = category;
      _searchController.text = category.label;
    });
    _focusNode.unfocus();
    _fromFocusNode.unfocus();
    _toFocusNode.unfocus();
    _suppressMapPointDetails();

    try {
      var isRec = category.poiClassValue == EsriMapSearchService.RECREATION_CLASS;
      var allResults = <MapSearchResult>[];
      final isStudy = category.poiClassValue == 'Library';
      final isParking = category.poiClassValue == 'Parking';
      final isFood = category.poiClassValue == EsriMapSearchService.DINING_AND_BEVERAGE_CLASS;

      if (category.poiClassValue == EsriMapSearchService.LECTURE_HALLS_CLASS) {
        allResults = await EsriMapSearchService.fetchLectureHallResults();
      } else if (isStudy) {
        final legs = await Future.wait([
          _studyLeg(EsriMapSearchService.queryBuildings('library')),
          _studyLeg(EsriMapSearchService.queryPOIsByClass('Student Services')),
          // Load-bearing keyword: it matches the "Computer Labs" subcategory
          // label and keeps the payload small; mergeStudyResults validates
          // subtitles for precision.
          _studyLeg(EsriMapSearchService.queryPOIs('Computer Lab')),
          _studyLeg(EsriMapSearchService.loadMapPointAsset('assets/esri_map_assets/studyExceptions.json')),
        ]);
        allResults = EsriMapSearchService.mergeStudyResults(
          libraryBuildings: legs[0],
          studentServices: legs[1],
          computerLabs: legs[2],
          exceptions: legs[3],
        );
      } else if (isRec) {
        allResults = await EsriMapSearchService.fetchRecreationResults();
      } else if (isParking) {
        // MA-719: broaden Parking to include bike, scooter, accessible, and EV spots
        final baseSearch = EsriMapSearchService.queryPOIsByClass(category.poiClassValue);
        final extraSearches = <Future<List<MapSearchResult>>>[
          _studyLeg(EsriMapSearchService.queryPOIs('bike')),
          _studyLeg(EsriMapSearchService.queryPOIs('bicycle')),
          _studyLeg(EsriMapSearchService.queryPOIs('scooter')),
          _studyLeg(EsriMapSearchService.queryPOIs('accessible')),
          _studyLeg(EsriMapSearchService.queryPOIs('EV charging')),
        ];

        final baseResults = await baseSearch;
        final extraResultsLists = await Future.wait(extraSearches);

        // Keep only extras from the Mobility category (EV charging, bike hubs, etc.)
        final validExtraResults = extraResultsLists.expand((r) => r).where((r) => r.subtitle.startsWith('Mobility'));

        allResults = [...baseResults, ...validExtraResults];
      } else if (isFood) {
        allResults = await EsriMapSearchService.fetchFoodResults();
      } else {
        allResults = await EsriMapSearchService.queryPOIsByClass(category.poiClassValue);
      }

      // Deduplicate by name and coordinates so same-named POIs, such as
      // vending machines, do not hide one another.
      final uniqueResultKeys = <String>{};
      allResults = allResults.where((r) => uniqueResultKeys.add('${r.name}|${r.latitude}|${r.longitude}')).toList();

      await _waitForMinimumSearchLoadingTime(loadingStopwatch);
      final isStale = !canPerformMapActions || requestId != _searchRequestId;
      if (isStale) return;

      final userLoc = _getUserLatLng();
      if (userLoc != null) {
        allResults.sort((a, b) {
          final distA = EsriMapSearchService.distanceMeters(userLoc.$1, userLoc.$2, a.latitude, a.longitude);
          final distB = EsriMapSearchService.distanceMeters(userLoc.$1, userLoc.$2, b.latitude, b.longitude);
          return distA.compareTo(distB);
        });
        _plotResultsOnMap(allResults);
        if (allResults.isNotEmpty) {
          final closest = allResults.first;
          final p = ArcGISPoint(x: closest.longitude, y: closest.latitude, spatialReference: SpatialReference.wgs84);
          _showCalloutForGraphic(closest, _graphicsOverlay.graphics.first);
          _setMapViewpointAnimated(Viewpoint.fromCenter(p, scale: 18000));
        }
      } else {
        allResults.sort((a, b) => a.name.compareTo(b.name));
        _plotResultsOnMap(allResults);
        _zoomToResults(allResults);
      }

      setState(() {
        _allCategoryResults = allResults;
        _showCategoryList = allResults.isNotEmpty;
        _isSearching = false;
      });
      if (allResults.isEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('No ${category.label.toLowerCase()} locations found.')));
      }
    } catch (e) {
      debugPrint('Category search error: $e');
      await _waitForMinimumSearchLoadingTime(loadingStopwatch);
      final isStale = !canPerformMapActions || requestId != _searchRequestId;
      if (isStale) return;
      setState(() {
        _mappedResults = [];
        _allCategoryResults = [];
        _isSearching = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Couldn't load ${category.label.toLowerCase()} locations.")));
    }
  }

  Future<void> _performClassSearch(String classValue) async {
    final category = EsriSearchCategory(
      label: _labelForClass(classValue),
      icon: _iconForClass(classValue),
      poiClassValue: classValue,
    );
    await _performCategorySearch(category);
  }

  // ---------------------------------------------------------------------------
  // Map Graphics & Pin Plotting
  // ---------------------------------------------------------------------------

  void _plotResultsOnMap(List<MapSearchResult> results) {
    if (!canPerformMapActions) return;
    _dismissCallout();
    _graphicsOverlay.graphics.clear();
    _mappedResults = results;
    for (int i = 0; i < math.min(results.length, _MAX_DISPLAYED_MARKERS); i++) {
      final result = results[i];
      final isBuilding = result.source == MapSearchSource.building;

      if (result.footprint is Polygon && (results.length == 1 || result == _selectedResult)) {
        final footprintGraphic = Graphic(
          geometry: result.footprint as Polygon,
          symbol: SimpleFillSymbol(
            style: SimpleFillSymbolStyle.solid,
            color: Colors.blue.withOpacity(0.3),
            outline: SimpleLineSymbol(style: SimpleLineSymbolStyle.solid, color: Colors.blue, width: 2),
          ),
        );
        footprintGraphic.attributes['resultIndex'] = i;
        _graphicsOverlay.graphics.add(footprintGraphic);
      }

      final point = ArcGISPoint(x: result.longitude, y: result.latitude, spatialReference: SpatialReference.wgs84);
      final graphic = Graphic(
        geometry: point,
        symbol: SimpleMarkerSymbol(
          style: SimpleMarkerSymbolStyle.circle,
          color: isBuilding ? Colors.blue : Colors.red,
          size: 14,
        ),
      );
      graphic.attributes['resultIndex'] = i;
      _graphicsOverlay.graphics.add(graphic);
    }
  }

  void _suppressMapPointDetails() {
    _dismissCallout();
    _poiGraphicsOverlay.graphics.clear();
    setState(() {
      _mapPointsSuppressed = true;
      _showMapPointLayerPanel = false;
    });
  }

  void _plotMapPointResults() {
    if (!canPerformMapActions) return;
    if (_mapPointsSuppressed) return;
    _dismissCallout();
    _poiGraphicsOverlay.graphics.clear();
    for (final entry in _mapPointResults.entries) {
      if (_layerVisible[entry.key] != true) continue;
      final color = colorFromHex(_config?.layers[entry.key]?.color);

      for (int i = 0; i < entry.value.length; i++) {
        if (_poiGraphicsOverlay.graphics.length >= _MAX_DISPLAYED_MARKERS) break;
        final result = entry.value[i];
        final point = ArcGISPoint(x: result.longitude, y: result.latitude, spatialReference: SpatialReference.wgs84);
        final graphic = Graphic(
          geometry: point,
          symbol: SimpleMarkerSymbol(style: SimpleMarkerSymbolStyle.circle, color: color, size: 14),
        );
        graphic.attributes['resultIndex'] = i;
        graphic.attributes['layerKey'] = entry.key;
        _poiGraphicsOverlay.graphics.add(graphic);
      }
    }
  }

  void _zoomToResults(List<MapSearchResult> results) {
    if (!canPerformMapActions) return;
    final isResultsEmpty = results.isEmpty;
    if (isResultsEmpty) return;

    final isSingleResult = results.length == 1;
    if (isSingleResult) {
      final r = results.first;
      _setMapViewpointAnimated(
        Viewpoint.fromCenter(
          ArcGISPoint(x: r.longitude, y: r.latitude, spatialReference: SpatialReference.wgs84),
          scale: 18000,
        ),
      );
      return;
    }

    // Find the median coordinate to locate the densest cluster, ignoring outliers
    final lats = results.map((r) => r.latitude).toList()..sort();
    final lngs = results.map((r) => r.longitude).toList()..sort();

    final medianLat = lats[lats.length ~/ 2];
    final medianLng = lngs[lngs.length ~/ 2];

    _setMapViewpointAnimated(
      Viewpoint.fromCenter(
        ArcGISPoint(x: medianLng, y: medianLat, spatialReference: SpatialReference.wgs84),
        scale: 24000,
      ),
    );
  }

  /// Dismisses the active map pin callout, if any.
  void _dismissCallout() {
    if (!canPerformMapActions) return;
    _mapViewController.callout.dismiss();
    _graphicsOverlay.clearSelection();
    _poiGraphicsOverlay.clearSelection();
  }

  void _seeAllCategoryResults() {
    if (!canPerformMapActions) return;
    final isAllCategoryResultsEmpty = _allCategoryResults.isEmpty;
    if (isAllCategoryResultsEmpty) return;
    _zoomToResults(_allCategoryResults);
  }

  void _selectResult(MapSearchResult result) {
    if (!canPerformMapActions) return;
    _cancelPendingSearch();
    _dismissCallout();
    final isRouteModeActive = _showRouteFields && _activeRouteField != null;
    if (isRouteModeActive) {
      final isFromActive = _activeRouteField == 'from';
      final isToActive = _activeRouteField == 'to';
      if (isFromActive) {
        _fromController.text = result.name;
        _fromLatLng = (result.latitude, result.longitude);
        _graphicsOverlay.graphics.clear();
        setState(() {
          _showResults = false;
          _showSuggestions = false;
          _mappedResults = [];
          _allCategoryResults = [];
          _showCategoryList = false;
          _activeCategory = null;
        });
        _fromFocusNode.unfocus();
        final hasRouteDestination = _routeDestination != null;
        if (hasRouteDestination) _solveRoute(_routeDestination!, originLatLng: _fromLatLng);
      } else if (isToActive) {
        _toController.text = result.name;
        _routeDestination = result;
        _graphicsOverlay.graphics.clear();
        setState(() {
          _selectedResult = result;
          _lastSelectedResult = result;
          _showResults = false;
          _showSuggestions = false;
          _mappedResults = [];
          _allCategoryResults = [];
          _showCategoryList = false;
          _activeCategory = null;
        });
        _toFocusNode.unfocus();
        _solveRoute(result, originLatLng: _fromLatLng);
      }
      _addToRecentSearches(result);
      return;
    }

    _graphicsOverlay.graphics.clear();
    final point = ArcGISPoint(x: result.longitude, y: result.latitude, spatialReference: SpatialReference.wgs84);
    final isBuilding = result.source == MapSearchSource.building;
    final graphic = Graphic(
      geometry: point,
      symbol: SimpleMarkerSymbol(
        style: SimpleMarkerSymbolStyle.circle,
        color: isBuilding ? Colors.blue : Colors.red,
        size: 14,
      ),
    );
    _graphicsOverlay.graphics.add(graphic);
    _showCalloutForGraphic(result, graphic);
    _setMapViewpointAnimated(Viewpoint.fromCenter(point, scale: 5000));

    setState(() {
      _showResults = false;
      _showSuggestions = false;
      _searchController.text = result.name;
      _selectedResult = result;
      _lastSelectedResult = result;
    });
    _focusNode.unfocus();
    _addToRecentSearches(result);
  }

  Future<void> _onMapTap(Offset screenPoint) async {
    if (!canPerformMapActions) return;
    final hasClassMatches = _matchingPoiClasses.isNotEmpty && _searchController.text.isNotEmpty;
    final isDropdownVisible = _showSuggestions || _showResults || hasClassMatches;
    if (isDropdownVisible) {
      setState(() {
        _showSuggestions = false;
        _showResults = false;
        _matchingPoiClasses = [];
      });
      _focusNode.unfocus();
      return;
    }

    final mapPoint = _mapViewController.screenToLocation(screen: screenPoint);

    // Delay the loading indicator so fast responses (like empty taps) don't flash it
    bool isRequestFinished = false;
    Future.delayed(const Duration(milliseconds: 200), () {
      if (!isRequestFinished && canPerformMapActions) {
        setState(() {
          _loadingLocation = mapPoint;
        });
      }
    });

    try {
      final identifyResult = await _mapViewController.identifyGraphicsOverlay(
        _graphicsOverlay,
        screenPoint: screenPoint,
        tolerance: 12.0,
        maximumResults: 1,
      );
      if (!canPerformMapActions) return;

      final hasGraphics = identifyResult.graphics.isNotEmpty;
      if (hasGraphics) {
        isRequestFinished = true;
        if (mounted)
          setState(() {
            _loadingLocation = null;
          });
        final tappedGraphic = identifyResult.graphics.first;
        final index = tappedGraphic.attributes['resultIndex'] as int?;
        final isValidResultIndex = index != null && index >= 0 && index < _mappedResults.length;
        if (isValidResultIndex) _handlePinTap(_mappedResults[index], tappedGraphic);
        return;
      }
    } catch (e) {
      debugPrint('Identify error: $e');
    }

    if (!canPerformMapActions) return;
    try {
      final poiIdentifyResult = await _mapViewController.identifyGraphicsOverlay(
        _poiGraphicsOverlay,
        screenPoint: screenPoint,
        tolerance: 12.0,
        maximumResults: 1,
      );
      if (!canPerformMapActions) return;

      if (poiIdentifyResult.graphics.isNotEmpty) {
        isRequestFinished = true;
        if (mounted)
          setState(() {
            _loadingLocation = null;
          });
        final tappedGraphic = poiIdentifyResult.graphics.first;
        final layerKey = tappedGraphic.attributes['layerKey'] as String?;
        final index = tappedGraphic.attributes['resultIndex'] as int?;
        final results = layerKey == null ? null : _mapPointResults[layerKey];
        final isValidResultIndex = results != null && index != null && index >= 0 && index < results.length;
        if (isValidResultIndex) _handleMapPointPinTap(layerKey!, results[index], tappedGraphic);
        return;
      }
    } catch (e) {
      debugPrint('POI identify error: $e');
    }

    if (!canPerformMapActions) return;
    if (mapPoint != null) {
      final wgs84Point =
          GeometryEngine.project(mapPoint, outputSpatialReference: SpatialReference.wgs84) as ArcGISPoint?;
      final isValidPoint = wgs84Point != null && !wgs84Point.x.isNaN && !wgs84Point.y.isNaN;
      if (isValidPoint) {
        final buildingResult = await EsriMapSearchService.identifyBuildingAtCoordinate(wgs84Point.y, wgs84Point.x);
        if (!canPerformMapActions) return;
        isRequestFinished = true;
        if (mounted)
          setState(() {
            _loadingLocation = null;
          });
        if (buildingResult != null) {
          if (_allCategoryResults.isNotEmpty) _clearSearch();
          _plotResultsOnMap([buildingResult]);
          final hasGraphics = _graphicsOverlay.graphics.isNotEmpty;
          if (hasGraphics) _handlePinTap(buildingResult, _graphicsOverlay.graphics.last);
          return;
        } else {
          _dismissCallout();
        }
      }
    }

    isRequestFinished = true;
    if (mounted)
      setState(() {
        _loadingLocation = null;
      });
    _dismissCallout();
    final isSelectedResultNotNull = _selectedResult != null;
    if (isSelectedResultNotNull) _closeDetail();
  }

  /// Shows a place name above a plotted map pin without changing the search.

  void _showCalloutForGraphic(MapSearchResult result, Graphic graphic) {
    if (!canPerformMapActions) return;
    final isBuilding = result.source == MapSearchSource.building;
    final detail = (isBuilding && result.address.isNotEmpty) ? result.address : result.subtitle;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final diningProvider = Provider.of<DiningDataProvider>(context, listen: false);
    final parkingProvider = Provider.of<ParkingDataProvider>(context, listen: false);
    final availabilityProvider = Provider.of<AvailabilityDataProvider>(context, listen: false);

    _graphicsOverlay.clearSelection();
    _poiGraphicsOverlay.clearSelection();
    graphic.isSelected = true;
    _mapViewController.callout.showCalloutForGeoElement(
      graphic,
      leaderPosition: LeaderPosition.bottom,
      style: CalloutStyle(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        borderColor: isDark ? Colors.white24 : Colors.black26,
        borderRadius: 12,
        borderWidth: 0.5,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        minWidth: 96,
        // Removed maxWidth to allow the callout to size dynamically based on contextual data without clipping
        offset: const Offset(0, -10),
      ),
      contentBuilder: (_, __) => EsriMapCalloutContent(
        result: result,
        detail: detail,
        isDark: isDark,
        diningModels: diningProvider.diningModels,
        parkingModels: parkingProvider.parkingModels,
        availabilityModels: availabilityProvider.availabilityModels,
      ),
    );
  }

  void _handlePinTap(MapSearchResult result, Graphic graphic) {
    if (!canPerformMapActions) return;
    if (_showRouteFields) {
      _selectResultFromPin(result);
      return;
    }

    // Always show the callout when a pin is tapped, even if multiple results exist
    _showCalloutForGraphic(result, graphic);

    _selectResultFromPin(result, updateSearchText: false);
  }

  void _handleMapPointPinTap(String layerKey, MapSearchResult result, Graphic graphic) {
    if (!canPerformMapActions) return;
    if (_showRouteFields) {
      _handlePinTap(result, graphic);
      return;
    }

    _showCalloutForGraphic(result, graphic);
    setState(() {
      _activeMapPointLayerKey = layerKey;
      _selectedResult = result;
      _showCategoryList = false;
      _showMapPointLayerPanel = false;
      _showPoiSheet = true;
    });
  }

  void _handleMapPointPinTapFromGraphic(MapSearchResult result, Graphic graphic) {
    final layerKey = graphic.attributes['layerKey'] as String?;
    if (layerKey != null) _handleMapPointPinTap(layerKey, result, graphic);
  }

  void _closePoiSheet() {
    if (!canPerformMapActions) return;
    _dismissCallout();
    final canReopenSearchList = _allCategoryResults.isNotEmpty && !_showRouteFields && !_hasRoute && !_routeFailed;
    setState(() {
      _showPoiSheet = false;
      _showCategoryList = canReopenSearchList;
    });
  }

  void _selectResultFromPoiList(MapSearchResult result) {
    if (!canPerformMapActions) return;
    final layerKey = _activeMapPointLayerKey;
    final index = _poiResults.indexOf(result);
    if (layerKey == null || index < 0) {
      _selectResultFromPin(result);
      return;
    }

    for (final graphic in _poiGraphicsOverlay.graphics) {
      final isMatch = graphic.attributes['layerKey'] == layerKey && graphic.attributes['resultIndex'] == index;
      if (isMatch) {
        _handlePinTap(result, graphic);
        return;
      }
    }
    _selectResultFromPin(result);
  }

  String? _mapPointLayerForResult(MapSearchResult? result) {
    if (result == null) return null;
    for (final entry in _mapPointResults.entries) {
      if (entry.value.contains(result)) return entry.key;
    }
    return null;
  }

  void _selectResultFromList(MapSearchResult result) {
    if (!canPerformMapActions) return;
    final index = _mappedResults.indexOf(result);
    for (final graphic in _graphicsOverlay.graphics) {
      if (index >= 0 && graphic.attributes['resultIndex'] == index && graphic.geometry is ArcGISPoint) {
        _handlePinTap(result, graphic);
        return;
      }
    }
    _selectResultFromPin(result);
  }

  void _selectResultFromPin(MapSearchResult result, {bool updateSearchText = true}) {
    if (!canPerformMapActions) return;
    if (_showRouteFields) {
      final isFromActive = _activeRouteField == 'from';
      if (isFromActive) {
        _fromController.text = result.name;
        _fromLatLng = (result.latitude, result.longitude);
        _graphicsOverlay.graphics.clear();
        setState(() {
          _showResults = false;
          _showSuggestions = false;
          _mappedResults = [];
          _allCategoryResults = [];
          _showCategoryList = false;
          _activeCategory = null;
        });
        _fromFocusNode.unfocus();
        final hasRouteDestination = _routeDestination != null;
        if (hasRouteDestination) _solveRoute(_routeDestination!, originLatLng: _fromLatLng);
      } else {
        _toController.text = result.name;
        _routeDestination = result;
        _graphicsOverlay.graphics.clear();
        setState(() {
          _selectedResult = result;
          _lastSelectedResult = result;
          _showResults = false;
          _showSuggestions = false;
          _mappedResults = [];
          _allCategoryResults = [];
          _showCategoryList = false;
          _activeCategory = null;
        });
        _toFocusNode.unfocus();
        _solveRoute(result, originLatLng: _fromLatLng);
      }
      _addToRecentSearches(result);
      return;
    }

    final point = ArcGISPoint(x: result.longitude, y: result.latitude, spatialReference: SpatialReference.wgs84);
    _setMapViewpointAnimated(Viewpoint.fromCenter(point, scale: 5000));

    setState(() {
      _selectedResult = result;
      _lastSelectedResult = result;
      if (updateSearchText) _searchController.text = result.name;
      _showResults = false;
      _showSuggestions = false;
      _showCategoryList = false;
      _showPoiSheet = false;
    });
    _focusNode.unfocus();
    _addToRecentSearches(result);
  }

  void _closeDetail() {
    if (!canPerformMapActions) return;
    _dismissCallout();
    final canReopenList = !_showRouteFields && !_hasRoute && !_routeFailed;
    final owner = _mapPointLayerForResult(_selectedResult);
    if (canReopenList && owner != null) {
      setState(() {
        _activeMapPointLayerKey = owner;
        _selectedResult = null;
        _showPoiSheet = true;
      });
    } else if (canReopenList && _allCategoryResults.isNotEmpty) {
      setState(() {
        _selectedResult = null;
        _showCategoryList = true;
      });
    } else {
      _clearSearch();
    }
  }

  Future<void> _recenterOnUser() async {
    if (!canPerformMapActions) return;
    if (_isLocatingUser) return;
    setState(() => _isLocatingUser = true);

    try {
      final gps = await _getDeviceLocationEfficiently();
      if (!canPerformMapActions) return;
      if (gps == null) {
        if (canPerformMapActions) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Unable to get your current location.')));
        }
        return;
      }
      debugPrint('\x1B[32m[Center on Me] Coordinates obtained: Lat: ${gps.$1}, Lng: ${gps.$2}\x1B[0m');
      if (!canPerformMapActions) return;

      _ignoreViewpointReset = true;
      setState(() => _isLocationActive = true);

      // Do not await the animation, as it can occasionally hang and stall the UI spinner
      _setMapViewpointAnimated(
        Viewpoint.fromCenter(ArcGISPoint(x: gps.$2, y: gps.$1, spatialReference: SpatialReference.wgs84), scale: 10000),
      ).then((_) {
        if (canPerformMapActions) {
          setState(() {
            _ignoreViewpointReset = false;
          });
        }
      });
    } catch (e) {
      debugPrint('Location error: $e');
      if (!canPerformMapActions) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Unable to get your current location.')));
    } finally {
      if (canPerformMapActions) setState(() => _isLocatingUser = false);
    }
  }

  Future<bool> _setMapViewpointAnimated(Viewpoint viewpoint) =>
      performMapAction(() => _mapViewController.setViewpointAnimated(viewpoint)) ?? Future.value(false);

  void _recenterOnView() {
    if (!canPerformMapActions) return;
    _ignoreViewpointReset = true;
    setState(() {
      _isRecenterActive = true;
      _isLocationActive = false;
    });
    Future.delayed(const Duration(milliseconds: 600), () {
      if (canPerformMapActions) {
        setState(() {
          _ignoreViewpointReset = false;
          _isRecenterActive = false;
        });
      }
    });

    final isNotDefaultScene = _sceneMode != 'default';
    if (isNotDefaultScene) {
      final isBuilding3D = _sceneMode == 'building3d';
      if (isBuilding3D) {
        _scene3DKey.currentState?.snapToNorth();
      } else {
        _sceneDroneKey.currentState?.snapToNorth();
      }
      return;
    }

    final isSelectedResultNotNull = _selectedResult != null;
    final hasLastResultNoMapped = _lastSelectedResult != null && _mappedResults.isEmpty;
    final hasMappedResults = _mappedResults.isNotEmpty;

    if (isSelectedResultNotNull) {
      _setMapViewpointAnimated(
        Viewpoint.fromCenter(
          ArcGISPoint(
            x: _selectedResult!.longitude,
            y: _selectedResult!.latitude,
            spatialReference: SpatialReference.wgs84,
          ),
          scale: 5000,
        ),
      );
    } else if (hasLastResultNoMapped) {
      _setMapViewpointAnimated(
        Viewpoint.fromCenter(
          ArcGISPoint(
            x: _lastSelectedResult!.longitude,
            y: _lastSelectedResult!.latitude,
            spatialReference: SpatialReference.wgs84,
          ),
          scale: 5000,
        ),
      );
    } else if (hasMappedResults) {
      _zoomToResults(_mappedResults);
    } else {
      _setMapViewpointAnimated(
        Viewpoint.fromCenter(
          ArcGISPoint(x: -117.2340, y: 32.8801, spatialReference: SpatialReference.wgs84),
          scale: 24000,
        ),
      );
    }
  }

  void _snapToNorth() {
    if (!canPerformMapActions) return;
    final isNotDefaultScene = _sceneMode != 'default';
    if (isNotDefaultScene) {
      final isBuilding3D = _sceneMode == 'building3d';
      if (isBuilding3D) {
        _scene3DKey.currentState?.snapToNorth();
      } else {
        _sceneDroneKey.currentState?.snapToNorth();
      }
      return;
    }
    _mapViewController.setViewpointRotation(angleDegrees: 0);
  }

  void _zoomIn() {
    if (!canPerformMapActions) return;
    if (_sceneMode != 'default') return; // Not implemented for 3D yet
    final vp = _mapViewController.getCurrentViewpoint(ViewpointType.centerAndScale);
    final isValidPoint = vp != null && vp.targetGeometry is ArcGISPoint;
    if (isValidPoint) {
      _setMapViewpointAnimated(Viewpoint.fromCenter(vp!.targetGeometry as ArcGISPoint, scale: _currentScale / 2.0));
    }
  }

  void _zoomOut() {
    if (!canPerformMapActions) return;
    if (_sceneMode != 'default') return; // Not implemented for 3D yet
    final vp = _mapViewController.getCurrentViewpoint(ViewpointType.centerAndScale);
    final isValidPoint = vp != null && vp.targetGeometry is ArcGISPoint;
    if (isValidPoint) {
      _setMapViewpointAnimated(Viewpoint.fromCenter(vp!.targetGeometry as ArcGISPoint, scale: _currentScale * 2.0));
    }
  }

  void _clearSearch() {
    if (!canPerformMapActions) return;
    _cancelPendingSearch();
    _dismissCallout();
    _searchController.clear();
    _fromController.clear();
    _toController.clear();
    _graphicsOverlay.graphics.clear();
    _routeGraphicsOverlay.graphics.clear();
    setState(() {
      _hasRoute = false;
      widget.session.routeGraphics.clear();
      _routeFailed = false;
      _travelMode = 'Walking';
      _routeTravelTimeMinutes = 0;
      _routeManeuvers = [];
      _showRouteFields = false;
      _searchResults = [];
      _matchingPoiClasses = [];
      _mappedResults = [];
      _allCategoryResults = [];
      _showResults = false;
      _isSearching = false;
      _showSuggestions = false;
      _showCategoryList = false;
      _showPoiSheet = false;
      _mapPointsSuppressed = false;
      _activeCategory = null;
      _selectedResult = null;
      _lastSelectedResult = null;
      _activeRouteField = null;
      _fromLatLng = null;
      _routeDestination = null;
    });
    _plotMapPointResults();
  }

  void _clearRoute() {
    if (!canPerformMapActions) return;
    _cancelPendingSearch();
    _dismissCallout();
    _routeGraphicsOverlay.graphics.clear();
    widget.session.routeGraphics.clear();
    final destination = _selectedResult;
    final isDestinationNotNull = destination != null;
    if (isDestinationNotNull) {
      final point = ArcGISPoint(
        x: destination.longitude,
        y: destination.latitude,
        spatialReference: SpatialReference.wgs84,
      );
      final isBuilding = destination.source == MapSearchSource.building;
      _graphicsOverlay.graphics.clear();
      _graphicsOverlay.graphics.add(
        Graphic(
          geometry: point,
          symbol: SimpleMarkerSymbol(
            style: SimpleMarkerSymbolStyle.circle,
            color: isBuilding ? Colors.blue : Colors.red,
            size: 14,
          ),
        ),
      );
      _setMapViewpointAnimated(Viewpoint.fromCenter(point, scale: 5000));
    }

    setState(() {
      _isSearching = false;
      _hasRoute = false;
      _routeFailed = false;
      _travelMode = 'Walking';
      _routeTravelTimeMinutes = 0;
      _routeManeuvers = [];
      _showRouteFields = false;
      _activeRouteField = null;
      _fromLatLng = null;
      _routeDestination = null;
    });
  }

  // ---------------------------------------------------------------------------
  // Route Navigation Solver
  // ---------------------------------------------------------------------------

  Future<void> _solveRoute(MapSearchResult destination, {String? travelMode, (double, double)? originLatLng}) async {
    if (!canPerformMapActions) return;
    if (!FeatureFlags.MAP_ROUTING_ENABLED) return;

    final mode = travelMode ?? _travelMode;
    setState(() {
      _isRouting = true;
      _routeFailed = false;
      _travelMode = mode;
      _showPoiSheet = false;
    });

    var userLatLng = originLatLng;
    if (userLatLng == null) userLatLng = await _getDeviceLocationEfficiently();
    if (!canPerformMapActions) return;

    final isUserLatLngNull = userLatLng == null;
    if (isUserLatLngNull) {
      setState(() => _isRouting = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please enable location or manually enter starting location'),
            duration: Duration(seconds: 3),
          ),
        );
      }
      return;
    }

    final routeRes = await EsriMapRouteService.solveRoute(
      originLatLng: userLatLng,
      destination: destination,
      travelMode: mode,
    );
    if (!canPerformMapActions) return;

    final isRouteResNull = routeRes == null;
    if (!isRouteResNull) {
      _routeTravelTimeMinutes = routeRes.travelTimeMinutes;
      _routeManeuvers = routeRes.directionManeuvers;
    }

    _routeGraphicsOverlay.graphics.clear();

    if (isRouteResNull) {
      final builder = PolylineBuilder(spatialReference: SpatialReference.wgs84);
      builder.addPoint(ArcGISPoint(x: userLatLng.$2, y: userLatLng.$1, spatialReference: SpatialReference.wgs84));
      builder.addPoint(
        ArcGISPoint(x: destination.longitude, y: destination.latitude, spatialReference: SpatialReference.wgs84),
      );

      _routeGraphicsOverlay.graphics.add(
        Graphic(
          geometry: builder.toGeometry(),
          symbol: SimpleLineSymbol(style: SimpleLineSymbolStyle.dash, color: Colors.blue, width: 3),
        ),
      );
    } else {
      final hasRouteGeometry = routeRes.routeGeometry != null;
      if (hasRouteGeometry) {
        _routeGraphicsOverlay.graphics.add(
          Graphic(
            geometry: routeRes.routeGeometry!,
            symbol: SimpleLineSymbol(style: SimpleLineSymbolStyle.solid, color: Colors.blue, width: 4),
          ),
        );
      }
    }

    final whiteOutline = SimpleLineSymbol(style: SimpleLineSymbolStyle.solid, color: Colors.white, width: 2);
    final destPoint = ArcGISPoint(
      x: destination.longitude,
      y: destination.latitude,
      spatialReference: SpatialReference.wgs84,
    );
    _routeGraphicsOverlay.graphics.add(
      Graphic(
        geometry: destPoint,
        symbol: SimpleMarkerSymbol(style: SimpleMarkerSymbolStyle.circle, color: Colors.red, size: 12)
          ..outline = whiteOutline,
      ),
    );
    _routeGraphicsOverlay.graphics.add(
      Graphic(
        geometry: destPoint,
        symbol: TextSymbol(text: 'Destination', color: Colors.black, size: 14)
          ..haloColor = Colors.white
          ..haloWidth = 2
          ..offsetY = -15,
      ),
    );

    final originPoint = ArcGISPoint(x: userLatLng.$2, y: userLatLng.$1, spatialReference: SpatialReference.wgs84);
    _routeGraphicsOverlay.graphics.add(
      Graphic(
        geometry: originPoint,
        symbol: SimpleMarkerSymbol(style: SimpleMarkerSymbolStyle.circle, color: Colors.green, size: 12)
          ..outline = whiteOutline,
      ),
    );
    _routeGraphicsOverlay.graphics.add(
      Graphic(
        geometry: originPoint,
        symbol: TextSymbol(text: 'Start', color: Colors.black, size: 14)
          ..haloColor = Colors.white
          ..haloWidth = 2
          ..offsetY = -15,
      ),
    );

    if (isRouteResNull) {
      final builder = PolylineBuilder(spatialReference: SpatialReference.wgs84);
      builder.addPoint(originPoint);
      builder.addPoint(destPoint);
      final extent = builder.toGeometry().extent;
      final padded = Envelope.fromXY(
        xMin: extent.xMin - 0.005,
        yMin: extent.yMin - 0.005,
        xMax: extent.xMax + 0.005,
        yMax: extent.yMax + 0.005,
        spatialReference: SpatialReference.wgs84,
      );
      _setMapViewpointAnimated(Viewpoint.fromTargetExtent(padded));
    } else {
      final hasPaddedExtent = routeRes.paddedExtent != null;
      if (hasPaddedExtent) _setMapViewpointAnimated(Viewpoint.fromTargetExtent(routeRes.paddedExtent!));
    }

    _graphicsOverlay.graphics.clear();
    _mappedResults = [];
    _allCategoryResults = [];

    if (mounted) {
      setState(() {
        _isRouting = false;
        _routeFailed = isRouteResNull;
        _hasRoute = !isRouteResNull;
        _showRouteFields = true;
        _showCategoryList = false;
        _activeCategory = null;
        _selectedResult = destination;
        _lastSelectedResult = destination;
      });
    }
  }

  // ---------------------------------------------------------------------------
  // Helper getters & AI callbacks
  // ---------------------------------------------------------------------------

  (double lat, double lng)? _getUserLatLng() => _mapGalleryMode ? (_galleryOptions['userLocation'] == true ? (32.879, -117.236) : null) : readMapController(() {
    final pos = _mapViewController.locationDisplay.location?.position;
    final isPosNull = pos == null;
    if (isPosNull) return null;
    final wgs = GeometryEngine.project(pos, outputSpatialReference: SpatialReference.wgs84) as ArcGISPoint?;
    final isWgsNull = wgs == null;
    if (isWgsNull) return null;
    final isWgsNaN = wgs.x.isNaN || wgs.y.isNaN;
    if (isWgsNaN) return null;
    return (wgs.y, wgs.x);
  });

  Envelope? _getViewportEnvelopeWGS84() => _mapGalleryMode ? _galleryEnvelope() : readMapController(() {
    final vp = _mapViewController.getCurrentViewpoint(ViewpointType.boundingGeometry);
    final geom = vp?.targetGeometry;
    final isGeomNull = geom == null;
    if (isGeomNull) return null;
    final projected = GeometryEngine.project(geom, outputSpatialReference: SpatialReference.wgs84);
    return projected as Envelope?;
  });

  Future<void> _saveLocationToHive(double lat, double lng) async {
    if (!_canRunMapWork) return;
    try {
      final box = await Hive.openBox('mapLocationCache');
      if (!_canRunMapWork) return;
      await box.putAll({'lat': lat, 'lng': lng});
    } catch (_) {}
  }

  Future<(double, double)?> _loadLocationFromHive() async {
    try {
      final box = await Hive.openBox('mapLocationCache');
      final lat = box.get('lat') as double?;
      final lng = box.get('lng') as double?;
      if (lat != null && lng != null) return (lat, lng);
    } catch (_) {}
    return null;
  }

  IconData _iconForResult(MapSearchResult result) {
    final isBuilding = result.source == MapSearchSource.building;
    return isBuilding ? Icons.business : Icons.place;
  }

  IconData _iconForClass(String classValue) {
    return _categories
        .firstWhere(
          (c) => c.poiClassValue.toLowerCase() == classValue.toLowerCase(),
          orElse: () => const EsriSearchCategory(label: '', icon: Icons.place, poiClassValue: ''),
        )
        .icon;
  }

  String _labelForClass(String classValue) {
    final match = _categories.where((c) => c.poiClassValue.toLowerCase() == classValue.toLowerCase());
    final hasMatch = match.isNotEmpty;
    return hasMatch ? match.first.label : classValue;
  }

  Future<void> _launchWebsite(String url) async {
    if (!canPerformMapActions) return;
    final uri = Uri.parse(url);
    final canLaunch = await canLaunchUrl(uri);
    if (!canPerformMapActions) return;
    if (canLaunch) await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _onAiLocationSelected(AiSearchResult result) {
    if (!canPerformMapActions) return;
    _searchController.text = result.name;
    final point = ArcGISPoint(x: result.longitude, y: result.latitude, spatialReference: SpatialReference.wgs84);
    _graphicsOverlay.graphics.clear();
    _graphicsOverlay.graphics.add(
      Graphic(
        geometry: point,
        symbol: SimpleMarkerSymbol(style: SimpleMarkerSymbolStyle.circle, color: Colors.red, size: 14),
      ),
    );
    _setMapViewpointAnimated(Viewpoint.fromCenter(point, scale: 5000));
    final mapResult = MapSearchResult(
      name: result.name,
      subtitle: result.subtitle,
      latitude: result.latitude,
      longitude: result.longitude,
      source: MapSearchSource.poi,
      address: result.address,
    );
    setState(() {
      _showResults = false;
      _showSuggestions = false;
      _selectedResult = mapResult;
      _lastSelectedResult = mapResult;
    });
    _addToRecentSearches(mapResult);
  }

  void _onAiRouteRequested(List<AiSearchResult> stops) {
    if (!canPerformMapActions) return;
    final isStopsEmpty = stops.isEmpty;
    if (isStopsEmpty) return;

    final AiSearchResult destination = stops.last;
    final hasMultipleStops = stops.length >= 2;
    final AiSearchResult? origin = hasMultipleStops ? stops.first : null;

    final destResult = MapSearchResult(
      name: destination.name,
      subtitle: destination.subtitle,
      latitude: destination.latitude,
      longitude: destination.longitude,
      source: MapSearchSource.poi,
      address: destination.address,
    );

    final hasOrigin = origin != null;
    if (hasOrigin) {
      _fromController.text = origin.name;
      _fromLatLng = (origin.latitude, origin.longitude);
    } else {
      final gps = _getUserLatLng();
      final hasGps = gps != null;
      _fromController.text = hasGps ? 'My Location' : '';
      _fromLatLng = gps;
    }

    _toController.text = destination.name;
    _routeDestination = destResult;
    _graphicsOverlay.graphics.clear();
    setState(() {
      _showRouteFields = true;
      _selectedResult = null;
      _mappedResults = [];
      _allCategoryResults = [];
      _showCategoryList = false;
      _activeCategory = null;
    });
    _solveRoute(destResult, originLatLng: _fromLatLng);
  }

  void _onFocusChanged() {
    if (!canPerformMapActions) return;
    _hideSearchOverlayWhenUnfocused();
    if (_focusNode.hasFocus) {
      _dismissCallout();
      setState(() {
        _showLayersPanel = false;
        _showTransitLegendPanel = false;
        _showMapPointLayerPanel = false;
      });
      final isSearchFocusEmpty = _searchController.text.isEmpty;
      if (isSearchFocusEmpty) {
        setState(() {
          _showSuggestions = true;
          _showResults = false;
        });
      }
    }
  }

  void _onFromFocusChanged() {
    if (!canPerformMapActions) return;
    _hideSearchOverlayWhenUnfocused();
    final hasFromFocus = _fromFocusNode.hasFocus;
    if (hasFromFocus) {
      setState(() {
        _showLayersPanel = false;
        _showTransitLegendPanel = false;
        _showMapPointLayerPanel = false;
        _activeRouteField = 'from';
        final isFromEmpty = _fromController.text.isEmpty;
        if (isFromEmpty) {
          _showSuggestions = true;
          _showResults = false;
        }
      });
      _detailSheetMinimized.value = true;
    }
  }

  void _onToFocusChanged() {
    if (!canPerformMapActions) return;
    _hideSearchOverlayWhenUnfocused();
    final hasToFocus = _toFocusNode.hasFocus;
    if (hasToFocus) {
      setState(() {
        _showLayersPanel = false;
        _showTransitLegendPanel = false;
        _showMapPointLayerPanel = false;
        _activeRouteField = 'to';
        final isToEmpty = _toController.text.isEmpty;
        if (isToEmpty) {
          _showSuggestions = true;
          _showResults = false;
        }
      });
      _detailSheetMinimized.value = true;
    }
  }

  void _hideSearchOverlayWhenUnfocused() {
    if (!canPerformMapActions) return;
    var hasFocus = _focusNode.hasFocus || _fromFocusNode.hasFocus || _toFocusNode.hasFocus;
    if (hasFocus) return;
    setState(() {
      _showSuggestions = false;
      _showResults = false;
      _matchingPoiClasses = [];
    });
  }

  void _onMapPointerDown(PointerDownEvent _) {
    if (!canPerformMapActions) return;
    if (_showTransitLegendPanel || _showMapPointLayerPanel) {
      setState(() {
        _showTransitLegendPanel = false;
        _showMapPointLayerPanel = false;
      });
      return;
    }
    if (_showLayersPanel) {
      setState(() => _showLayersPanel = false);
      return;
    }
    final isSheetOpen = (_showCategoryList || _showPoiSheet) && _selectedResult == null;
    if (isSheetOpen) {
      final sheetController = _showPoiSheet ? _poiSheetController : _categorySheetController;
      final isAttached = sheetController.isAttached;
      if (isAttached)
        sheetController.animateTo(0.15, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
    final isSelectedResultOpen = _selectedResult != null;
    if (isSelectedResultOpen) _detailSheetMinimized.value = true;
  }

  /// Builds invisible accessibility targets for the given plotted pins.
  List<Widget> _buildPinSemanticsNodes(
    List<MapSearchResult> results,
    GraphicsOverlay overlay,
    void Function(MapSearchResult result, Graphic graphic) onTap,
    BoxConstraints constraints,
  ) {
    if (!canPerformMapActions) return const [];
    final semanticsNodes = <Widget>[];
    final vp = _mapViewController.getCurrentViewpoint(ViewpointType.boundingGeometry);
    final mapSr = vp?.targetGeometry.spatialReference;

    for (int i = 0; i < results.length; i++) {
      final result = results[i];
      var mapPoint = ArcGISPoint(x: result.longitude, y: result.latitude, spatialReference: SpatialReference.wgs84);
      final hasValidSpatialReference = mapSr != null && mapPoint.spatialReference != null;
      if (hasValidSpatialReference) {
        try {
          final proj = GeometryEngine.project(mapPoint, outputSpatialReference: mapSr);
          mapPoint = proj as ArcGISPoint;
        } catch (_) {}
      }

      final screenPt = _mapViewController.locationToScreen(mapPoint: mapPoint);
      // Keep within visible bounds roughly
      final isWithinHorizontalBounds = screenPt.dx >= -50 && screenPt.dx <= constraints.maxWidth + 50;
      final isWithinVerticalBounds = screenPt.dy >= -50 && screenPt.dy <= constraints.maxHeight + 50;
      if (isWithinHorizontalBounds && isWithinVerticalBounds) {
        semanticsNodes.add(
          Positioned(
            left: screenPt.dx - 24,
            top: screenPt.dy - 48,
            child: Semantics(
              label: 'Map pin: ${result.name}',
              hint: 'Double tap to view details.',
              button: true,
              onTap: () {
                if (!canPerformMapActions) return;
                if (i < overlay.graphics.length) {
                  onTap(result, overlay.graphics[i]);
                } else {
                  _selectResultFromPin(result);
                }
              },
              child: const SizedBox(width: 48, height: 48),
            ),
          ),
        );
      }
    }
    return semanticsNodes;
  }

  // ---------------------------------------------------------------------------
  // Build Method
  // ---------------------------------------------------------------------------

  Widget _buildTransitLegend() {
    if (_isTransitLegendLoading) {
      return Card(
        color: Theme.of(context).scaffoldBackgroundColor.withOpacity(0.9),
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        child: const Padding(
          padding: EdgeInsets.all(12),
          child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
    }

    if (_transitLegend.isEmpty) return const SizedBox.shrink();

    return Card(
      color: Theme.of(context).scaffoldBackgroundColor.withOpacity(0.9),
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Transit Routes', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                ),
                Semantics(
                  button: true,
                  label: 'Close transit routes',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(4),
                    onTap: () => performMapAction(() => setState(() => _showTransitLegendPanel = false)),
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: ExcludeSemantics(child: Icon(Icons.close, size: 18)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final info in _transitLegend)
                      InkWell(
                        onTap: () {
                          final isVisible = _transitRouteVisibility[info.name] ?? true;
                          _toggleTransitRoute(info.name, !isVisible);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Opacity(
                            opacity: (_transitRouteVisibility[info.name] ?? true) ? 1.0 : 0.5,
                            child: Row(
                              children: [
                                Icon(
                                  (_transitRouteVisibility[info.name] ?? true)
                                      ? Icons.check_box
                                      : Icons.check_box_outline_blank,
                                  size: 16,
                                  color: Theme.of(context).brightness == Brightness.dark
                                      ? Colors.grey[400]
                                      : Theme.of(context).colorScheme.primary,
                                ),
                                const SizedBox(width: 8),
                                if (_transitLegendSwatches[info.name] != null)
                                  ExcludeSemantics(
                                    child: RawImage(image: _transitLegendSwatches[info.name], width: 16, height: 16),
                                  ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    info.name,
                                    style: const TextStyle(fontSize: 12),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMapPointLayerPanel(List<MapEntry<String, LayerEntry>> entries) {
    final theme = Theme.of(context);
    final accent = theme.brightness == Brightness.dark ? const Color(0xFFFFCD00) : theme.colorScheme.primary;

    Widget row(MapEntry<String, LayerEntry> entry) {
      final isActive = _showPoiSheet && _activeMapPointLayerKey == entry.key;
      final color = entry.value.color?.trim();
      final icon = iconDataForName(entry.value.icon ?? 'place');
      return Semantics(
        button: true,
        selected: isActive,
        label: entry.value.label,
        child: InkWell(
          onTap: () => performMapAction(() {
            setState(() {
              _activeMapPointLayerKey = entry.key;
              _showMapPointLayerPanel = false;
              _showPoiSheet = true;
            });
          }),
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  color == null || color.isEmpty
                      ? Icon(icon, size: 18, color: isActive ? accent : null)
                      : CircleAvatar(
                          radius: 12,
                          backgroundColor: colorFromHex(color),
                          child: Icon(icon, size: 14, color: Colors.white),
                        ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      entry.value.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, fontWeight: isActive ? FontWeight.bold : FontWeight.normal),
                    ),
                  ),
                  if (isActive) Icon(Icons.check, size: 16, color: accent),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Card(
      color: theme.scaffoldBackgroundColor.withValues(alpha: 0.9),
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Map Points', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                ),
                Semantics(
                  button: true,
                  label: 'Close map points',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(4),
                    onTap: () => performMapAction(() => setState(() => _showMapPointLayerPanel = false)),
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: ExcludeSemantics(child: Icon(Icons.close, size: 18)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [for (final entry in entries) row(entry)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_mapGalleryMode && _galleryOptions.containsKey('hostPending') && _galleryOptions['hostPending'] == true) return const SizedBox.expand();
    if (_mapGalleryMode && _galleryOptions['fallback'] != null) return _galleryFallback();
    // The dark basemap carries its own contrast: overlay chrome switches to
    // the app's dark theme even when the rest of the app is light (MA-728).
    final isDarkBasemap = _currentBasemapType == BasemapType.dark;
    final isDark = isDarkBasemap || Theme.of(context).brightness == Brightness.dark;
    final keyboardVisible = MediaQuery.of(context).viewInsets.bottom > 0;
    final actionsEnabled = canPerformMapActions;
    final shouldShowCatListPanel = actionsEnabled && _showCategoryList && _allCategoryResults.isNotEmpty;
    final shouldShowPoiListPanel =
        actionsEnabled &&
        _showPoiSheet &&
        _poiResults.isNotEmpty &&
        _selectedResult == null &&
        !shouldShowCatListPanel &&
        !_showRouteFields;

    final isDefaultScene = _sceneMode == 'default';
    final isBuilding3dScene = _sceneMode == 'building3d';
    final isDroneViewScene = _sceneMode == 'droneView';

    final indexedStackIndex = isBuilding3dScene ? 1 : (isDroneViewScene ? 2 : 0);

    final shouldShowScaleBar =
        _sceneMode == 'default' && _selectedResult == null && !shouldShowCatListPanel && !shouldShowPoiListPanel;
    final isFabVisible =
        _startupError == null &&
        !keyboardVisible &&
        !_showLayersPanel &&
        _selectedResult == null &&
        !shouldShowCatListPanel &&
        !_showSuggestions &&
        !_showResults;
    final isBottomChromeVisible = isFabVisible && !shouldShowPoiListPanel;
    final isLayersPanelVisible = actionsEnabled && _showLayersPanel && _config != null;
    final isSearchEnabledAndDefault = FeatureFlags.MAP_SEARCH_ENABLED && isDefaultScene && _startupError == null;
    final visibleMapPointResults = [
      if (!_mapPointsSuppressed)
        for (final entry in _mapPointResults.entries)
          if (_layerVisible[entry.key] == true) ...entry.value,
    ];
    final hasTransitLayer = _layerVisible['tritonTransit'] == true;
    final visibleMapPointEntries = <MapEntry<String, LayerEntry>>[
      if (_config != null)
        for (final entry in _config!.layers.entries)
          if (entry.value.isMapPointDetail && _layerVisible[entry.key] == true) entry,
    ];
    final hasVisibleMapPoints = !_mapPointsSuppressed && visibleMapPointEntries.isNotEmpty;
    final hasMappableResults = actionsEnabled && (_mappedResults.isNotEmpty || visibleMapPointResults.isNotEmpty);
    final isActiveTab = context.select<BottomNavigationBarProvider, bool>(
      (navigation) => navigation.currentIndex == NavigatorConstants.MAP_TAB,
    );

    final mapScaffold = Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          return buildEsriMapStack(
            children: [
              // Map View Stack (2D Map View vs 3D Scene View)
              buildEsriMapViewport(
                mapBuilder: (_) => _mapGalleryMode ? _galleryBackdrop(_currentBasemapType) : ArcGISMapView(
                  controllerProvider: () => _mapViewController,
                  onMapViewReady: () {
                    if (!_viewReady) LaunchDiagnostics.mark('Native map view ready');
                    _onMapViewReady();
                  },
                  onTap: _onMapTap,
                ),
                sceneIndex: indexedStackIndex,
                scene3D: _scene3DWidget,
                sceneDrone: _sceneDroneWidget,
                onPointerDown: _onMapPointerDown,
                errorMessage: _startupError,
                onRetry: _retryStartup,
                isRetryPending: isStartupRetryPending,
                isActiveTab: isActiveTab,
                isMapAttached: _mapGalleryMode || _mapAttached,
                isLoading: isMapStartupLoading,
              ),

              if (_mapGalleryMode && _galleryOptions['callout'] != null) _galleryCallout(context, isDark),
              // Hidden Semantics nodes for Map Pins / Graphics
              if (hasMappableResults && isDefaultScene)
                ListenableBuilder(
                  key: const Key('esri_pin_semantics'),
                  listenable: _viewpointDisplay.changes,
                  builder: (context, _) => Semantics(
                    sortKey: const OrdinalSortKey(4.0),
                    child: Stack(
                      children: [
                        ..._buildPinSemanticsNodes(_mappedResults, _graphicsOverlay, _handlePinTap, constraints),
                        ..._buildPinSemanticsNodes(
                          visibleMapPointResults,
                          _poiGraphicsOverlay,
                          _handleMapPointPinTapFromGraphic,
                          constraints,
                        ),
                      ],
                    ),
                  ),
                ),

              // Map controls stay behind search and slide-over panels.
              if (isFabVisible)
                Positioned(
                  key: const Key('esri_fab_cluster'),
                  top: MediaQuery.of(context).padding.top + 68,
                  right: 16,
                  child: Semantics(
                    sortKey: const OrdinalSortKey(5.0),
                    child: buildEsriMapControls(
                      enabled: actionsEnabled,
                      child: ValueListenableBuilder<double>(
                        valueListenable: _viewpointDisplay.rotation,
                        builder: (_, rotation, _) => EsriMapFabCluster(
                          isDark: isDark,
                          is3D: _sceneMode != 'default',
                          mapRotation: rotation,
                          isLocationActive: _isLocationActive,
                          isRecenterActive: _isRecenterActive,
                          onShowLayersPanel: () => performMapAction(
                            () => setState(() {
                              _showTransitLegendPanel = false;
                              _showMapPointLayerPanel = false;
                              _showLayersPanel = true;
                            }),
                          ),
                          onRecenterOnView: _recenterOnView,
                          onRecenterOnUser: _recenterOnUser,
                          onSnapToNorth: _snapToNorth,
                          onZoomIn: _zoomIn,
                          onZoomOut: _zoomOut,
                        ),
                      ),
                    ),
                  ),
                ),

              // Bottom-right center-on-me button
              if (isBottomChromeVisible && _sceneMode == 'default' && _controls.locationTrackingEnabled)
                ListenableBuilder(
                  key: const Key('esri_location_fab'),
                  listenable: _viewpointDisplay.changes,
                  builder: (context, _) {
                    double? screenAngle;
                    bool isUserVisible = false;

                    if (canUseMapController && !_isLocationActive) {
                      try {
                        final pos = _mapViewController.locationDisplay.location?.position;
                        final vp = _mapViewController.getCurrentViewpoint(ViewpointType.boundingGeometry);
                        final geom = vp?.targetGeometry;
                        if (pos != null && geom != null) {
                          final projectedPos = GeometryEngine.project(
                            pos,
                            outputSpatialReference: geom.spatialReference!,
                          );
                          isUserVisible = GeometryEngine.intersects(geometry1: projectedPos, geometry2: geom);

                          if (!isUserVisible) {
                            final screenPoint = _mapViewController.locationToScreen(
                              mapPoint: projectedPos as ArcGISPoint,
                            );
                            // FAB center is bottom: 100, right: 16, size: 48x48 -> center is 24px inwards
                            final fabX = constraints.maxWidth - 16 - 24;
                            final fabY = constraints.maxHeight - 100 - 24;

                            final dx = screenPoint.dx - fabX;
                            final dy = screenPoint.dy - fabY;
                            // angle from UP (negative Y)
                            screenAngle = math.atan2(dx, -dy);
                          }
                        }
                      } catch (_) {}
                    }

                    return Positioned(
                      bottom: 100,
                      right: 16,
                      child: Semantics(
                        sortKey: const OrdinalSortKey(6.0),
                        child: buildEsriMapControls(
                          enabled: actionsEnabled,
                          child: EsriMapLocationFab(
                            isDark: isDark,
                            isLocationActive: _isLocationActive,
                            isUserVisible: _mapGalleryMode ? (_galleryOptions['userVisible'] == true) : isUserVisible,
                            isLoading: _isLocatingUser,
                            bearingToUser: _mapGalleryMode ? (_galleryOptions['bearing'] as num?)?.toDouble() : screenAngle,
                            mapRotation: _mapRotation,
                            onRecenterOnUser: _recenterOnUser,
                          ),
                        ),
                      ),
                    );
                  },
                ),

              if (actionsEnabled && _loadingLocation != null)
                ListenableBuilder(
                  key: const Key('esri_loading_location'),
                  listenable: _viewpointDisplay.changes,
                  builder: (context, _) {
                    final screenPt = _mapViewController.locationToScreen(mapPoint: _loadingLocation!);
                    return Positioned(
                      left: screenPt.dx - 12,
                      top: screenPt.dy - 12,
                      child: Semantics(
                        sortKey: const OrdinalSortKey(7.0),
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: Theme.of(context).scaffoldBackgroundColor,
                            shape: BoxShape.circle,
                            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2))],
                          ),
                          padding: const EdgeInsets.all(4),
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: isDark ? Colors.white : Theme.of(context).primaryColor,
                          ),
                        ),
                      ),
                    );
                  },
                ),

              // Floating top search bar & suggestion panel
              if (isSearchEnabledAndDefault)
                Positioned(
                  key: const Key('esri_search_bar'),
                  top: 8,
                  left: 12,
                  right: 12,
                  child: Semantics(
                    sortKey: const OrdinalSortKey(1.0),
                    child: buildEsriMapControls(
                      enabled: actionsEnabled,
                      child: Column(
                        children: [
                          EsriMapSearchBar(
                            config: _config,
                            showRouteFields: _showRouteFields,
                            searchController: _searchController,
                            focusNode: _focusNode,
                            fromController: _fromController,
                            fromFocusNode: _fromFocusNode,
                            toController: _toController,
                            toFocusNode: _toFocusNode,
                            showSuggestions: _showSuggestions,
                            showResults: _showResults,
                            isSearching: _isSearching,
                            searchResults: _searchResults,
                            matchingPoiClasses: _matchingPoiClasses,
                            onPerformSearch: _submitSearch,
                            onChangeSearchText: _onMainQueryChanged,
                            onPerformClassSearch: _performClassSearch,
                            onSelectResult: _selectResult,
                            onClearSearch: _clearSearch,
                            onClearRoute: _clearRoute,
                            onSwapRouteFields: () {
                              if (!canPerformMapActions) return;
                              final tmpText = _fromController.text;
                              final tmpLatLng = _fromLatLng;
                              _fromController.text = _toController.text;
                              _toController.text = tmpText;
                              setState(() {
                                final hasRouteDestination = _routeDestination != null;
                                _fromLatLng = hasRouteDestination
                                    ? (_routeDestination!.latitude, _routeDestination!.longitude)
                                    : null;
                                final hasTmpLatLng = tmpLatLng != null;
                                _routeDestination = hasTmpLatLng
                                    ? MapSearchResult(
                                        name: tmpText,
                                        subtitle: '',
                                        latitude: tmpLatLng.$1,
                                        longitude: tmpLatLng.$2,
                                        source: MapSearchSource.building,
                                      )
                                    : null;
                              });
                              final canSolveRoute = _routeDestination != null && _fromLatLng != null;
                              if (canSolveRoute) _solveRoute(_routeDestination!, originLatLng: _fromLatLng);
                            },
                            onTapSearchField: () {
                              if (!canPerformMapActions) return;
                              final hasSelectedResult = _selectedResult != null;
                              if (hasSelectedResult || _showPoiSheet) {
                                setState(() {
                                  _selectedResult = null;
                                  _showPoiSheet = false;
                                });
                              }
                              final isSearchTextEmpty = _searchController.text.isEmpty;
                              if (isSearchTextEmpty) {
                                setState(() {
                                  _showSuggestions = true;
                                  _showResults = false;
                                });
                              }
                            },
                            onTapFromField: () {
                              if (!canPerformMapActions) return;
                              setState(() {
                                _activeRouteField = 'from';
                                _showSuggestions = true;
                                _showResults = false;
                              });
                            },
                            onTapToField: () {
                              if (!canPerformMapActions) return;
                              setState(() {
                                _activeRouteField = 'to';
                                _showSuggestions = true;
                                _showResults = false;
                              });
                            },
                            onChangedFromField: (text) {
                              if (!canPerformMapActions) return;
                              _fromLatLng = null;
                              final isLongEnough = text.length >= 3;
                              final isTextEmpty = text.isEmpty;
                              if (isLongEnough) {
                                _queueSearch(text);
                              } else if (isTextEmpty) {
                                _cancelPendingSearch();
                                setState(() {
                                  _isSearching = false;
                                  _showResults = false;
                                  _showSuggestions = true;
                                });
                              } else {
                                _cancelPendingSearch();
                                setState(() {
                                  _isSearching = false;
                                  _showResults = false;
                                  _showSuggestions = false;
                                });
                              }
                            },
                            onChangedToField: (text) {
                              if (!canPerformMapActions) return;
                              final isLongEnough = text.length >= 3;
                              final isTextEmpty = text.isEmpty;
                              if (isLongEnough) {
                                _queueSearch(text);
                              } else if (isTextEmpty) {
                                _cancelPendingSearch();
                                setState(() {
                                  _isSearching = false;
                                  _showResults = false;
                                  _showSuggestions = true;
                                });
                              } else {
                                _cancelPendingSearch();
                                setState(() {
                                  _isSearching = false;
                                  _showResults = false;
                                  _showSuggestions = false;
                                });
                              }
                            },
                            onClearFromField: () {
                              if (!canPerformMapActions) return;
                              _cancelPendingSearch();
                              _fromController.clear();
                              _fromLatLng = null;
                              setState(() {
                                _isSearching = false;
                                _showResults = false;
                                _showSuggestions = true;
                              });
                            },
                            onClearToField: () {
                              if (!canPerformMapActions) return;
                              _cancelPendingSearch();
                              _toController.clear();
                              setState(() {
                                _isSearching = false;
                                _showResults = false;
                                _showSuggestions = true;
                              });
                            },
                            onOpenAiSearch: () => performMapAction(
                              () => showModalBottomSheet(
                                context: context,
                                isScrollControlled: true,
                                backgroundColor: Colors.transparent,
                                builder: (_) => EsriAiSearchSheet(
                                  userLat: _getUserLatLng()?.$1,
                                  userLon: _getUserLatLng()?.$2,
                                  onLocationSelected: _onAiLocationSelected,
                                  onRouteRequested: _onAiRouteRequested,
                                ),
                              ),
                            ),
                            iconForClass: _iconForClass,
                            labelForClass: _labelForClass,
                            iconForResult: _iconForResult,
                          ),

                          // Suggestions panel (Category icons + Recent Search History)
                          if (_showSuggestions && !_showResults)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: EsriMapSuggestionsPanel(
                                key: _mapGalleryMode ? ValueKey(_galleryOptions['id']) : null,
                                categories: _categories,
                                recentSearches: _recentSearches,
                                showRouteFields: _showRouteFields,
                                activeRouteField: _activeRouteField,
                                onSelectCurrentLocation: () async {
                                  if (!canPerformMapActions) return;
                                  (double, double)? gps = await _getDeviceLocationEfficiently();
                                  if (!canPerformMapActions) return;
                                  if (gps == null) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Unable to get your current location.')),
                                      );
                                    }
                                    return;
                                  }
                                  _fromController.text = 'My Location';
                                  _fromLatLng = gps;
                                  if (mounted) {
                                    setState(() {
                                      _showSuggestions = false;
                                      _showResults = false;
                                    });
                                  }
                                  _fromFocusNode.unfocus();
                                  final hasRouteDestination = _routeDestination != null;
                                  if (hasRouteDestination) _solveRoute(_routeDestination!, originLatLng: _fromLatLng);
                                },
                                onSelectCategory: _performCategorySearch,
                                onSelectRecent: _selectResult,
                                onRemoveRecent: _removeFromRecentSearches,
                                onClearRecent: _clearRecentSearches,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),

              // Category results list panel
              if (shouldShowCatListPanel)
                Semantics(
                  key: const Key('category_list_panel_wrapper'),
                  sortKey: const OrdinalSortKey(1.5),
                  child: ListenableBuilder(
                    listenable: _viewpointDisplay.changes,
                    builder: (context, _) => EsriMapCategoryListPanel(
                      key: const Key('category_list_panel'),
                      controller: _categorySheetController,
                      activeCategory: _activeCategory,
                      allCategoryResults: _allCategoryResults,
                      viewportResults: EsriMapSearchService.filterToViewport(
                        _allCategoryResults,
                        _getViewportEnvelopeWGS84(),
                      ),
                      userLocation: _getUserLatLng(),
                      onClearSearch: _clearSearch,
                      onSeeAllResults: _seeAllCategoryResults,
                      onSelectResult: _selectResultFromList,
                      iconForResult: _iconForResult,
                    ),
                  ),
                ),

              // Points of Interest list panel
              if (shouldShowPoiListPanel)
                Semantics(
                  key: const Key('poi_list_panel_wrapper'),
                  sortKey: const OrdinalSortKey(1.5),
                  child: ListenableBuilder(
                    listenable: _viewpointDisplay.changes,
                    builder: (context, _) => EsriMapCategoryListPanel(
                      key: const Key('poi_list_panel'),
                      controller: _poiSheetController,
                      activeCategory: _pointsOfInterestCategory,
                      headerIconColor: _activeMapPointColor,
                      allCategoryResults: _poiResults,
                      viewportResults: EsriMapSearchService.filterToViewport(_poiResults, _getViewportEnvelopeWGS84()),
                      userLocation: _getUserLatLng(),
                      onClearSearch: _closePoiSheet,
                      onSeeAllResults: () => _zoomToResults(_poiResults),
                      onSelectResult: _selectResultFromPoiList,
                      iconForResult: _iconForResult,
                    ),
                  ),
                ),

              // Dynamic Google Maps-style Scale Bar Indicator
              if (shouldShowScaleBar)
                Positioned(
                  key: const Key('esri_scale_bar'),
                  bottom: 24,
                  right: 16,
                  child: Semantics(
                    sortKey: const OrdinalSortKey(8.0),
                    child: ValueListenableBuilder<double>(
                      valueListenable: _viewpointDisplay.scale,
                      builder: (_, scale, _) => EsriMapScaleBar(key: _mapGalleryMode ? ValueKey(_galleryOptions['id']) : null, scale: scale, isDark: isDark, autoFade: !_mapGalleryMode || _galleryOptions['scale'] != true),
                    ),
                  ),
                ),

              // Left-side FAB cluster and panels
              if ((hasTransitLayer || hasVisibleMapPoints) && isFabVisible && _sceneMode == 'default') ...[
                Positioned(
                  key: const Key('esri_left_fab_cluster'),
                  top: MediaQuery.of(context).padding.top + 68,
                  left: 16,
                  child: Semantics(
                    sortKey: const OrdinalSortKey(9.0),
                    child: buildEsriMapControls(
                      enabled: actionsEnabled,
                      child: EsriMapLeftFabCluster(
                        isDark: isDark,
                        isTransitPanelOpen: _showTransitLegendPanel,
                        isMapPointsPanelOpen: _showMapPointLayerPanel,
                        onTransitPressed: hasTransitLayer
                            ? () => performMapAction(() {
                                setState(() {
                                  _showLayersPanel = false;
                                  _showMapPointLayerPanel = false;
                                  _showTransitLegendPanel = !_showTransitLegendPanel;
                                });
                                if (_showTransitLegendPanel && _layerVisible['tritonTransit'] == true) {
                                  unawaited(_fetchTransitLegendInfos(_layerInstances['tritonTransit'] ?? []));
                                }
                              })
                            : null,
                        onMapPointsPressed: hasVisibleMapPoints
                            ? () => performMapAction(() {
                                setState(() {
                                  _showTransitLegendPanel = false;
                                  _showMapPointLayerPanel = !_showMapPointLayerPanel;
                                });
                              })
                            : null,
                      ),
                    ),
                  ),
                ),
                if (hasTransitLayer && _showTransitLegendPanel)
                  Positioned(
                    key: const Key('esri_transit_panel'),
                    top: MediaQuery.of(context).padding.top + 68,
                    left: 76,
                    child: Semantics(
                      sortKey: const OrdinalSortKey(9.1),
                      child: buildEsriMapControls(
                        enabled: actionsEnabled,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: math.min(260.0, constraints.maxWidth - 76.0 - 16.0),
                            maxHeight: math.max(
                              0.0,
                              constraints.maxHeight - MediaQuery.of(context).padding.top - 68.0 - 16.0,
                            ),
                          ),
                          child: _buildTransitLegend(),
                        ),
                      ),
                    ),
                  ),
                if (hasVisibleMapPoints && _showMapPointLayerPanel)
                  Positioned(
                    key: const Key('esri_map_points_panel'),
                    top: MediaQuery.of(context).padding.top + 68,
                    left: 76,
                    child: Semantics(
                      sortKey: const OrdinalSortKey(9.1),
                      child: buildEsriMapControls(
                        enabled: actionsEnabled,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: math.min(260.0, constraints.maxWidth - 76.0 - 16.0),
                            maxHeight: math.max(
                              0.0,
                              constraints.maxHeight - MediaQuery.of(context).padding.top - 68.0 - 16.0,
                            ),
                          ),
                          child: _buildMapPointLayerPanel(visibleMapPointEntries),
                        ),
                      ),
                    ),
                  ),
              ],

              // Selected Result Detail Slide-over
              buildEsriMapControls(
                enabled: actionsEnabled,
                child: AnimatedSwitcher(
                  key: const Key('esri_detail_switcher'),
                  duration: const Duration(milliseconds: 300),
                  switchInCurve: Curves.easeOutQuart,
                  switchOutCurve: Curves.easeInQuart,
                  transitionBuilder: (child, animation) {
                    final offsetAnimation = Tween<Offset>(
                      begin: const Offset(0.0, 1.0),
                      end: Offset.zero,
                    ).animate(animation);
                    return SlideTransition(position: offsetAnimation, child: child);
                  },
                  child: actionsEnabled && _selectedResult != null
                      ? Semantics(
                          key: ValueKey(_selectedResult!.name),
                          sortKey: const OrdinalSortKey(1.6),
                          child: LayoutBuilder(
                            builder: (context, constraints) => EsriMapDetailSlideOver(
                              minimizedNotifier: _detailSheetMinimized,
                              availableHeight: constraints.maxHeight,
                              result: _selectedResult!,
                              resultIcon: _iconForResult(_selectedResult!),
                              isRoutingMode: _isRouting,
                              hasRoute: _hasRoute,
                              routeFailed: _routeFailed,
                              travelMode: _travelMode,
                              routeTravelTimeMinutes: _routeTravelTimeMinutes,
                              routeManeuvers: _routeManeuvers,
                              fromLatLng: _fromLatLng,
                              onGetDirections: (res) {
                                if (!canPerformMapActions) return;
                                final gps = _getUserLatLng();
                                final hasGps = gps != null;
                                _fromController.text = hasGps ? 'My Location' : '';
                                _toController.text = res.name;
                                _routeDestination = res;
                                _graphicsOverlay.graphics.clear();
                                setState(() {
                                  _showRouteFields = true;
                                  _mappedResults = [];
                                  _allCategoryResults = [];
                                  _showCategoryList = false;
                                  _activeCategory = null;
                                });
                                _solveRoute(res);
                              },
                              onTravelModeChanged: (mode) {
                                if (!canPerformMapActions) return;
                                final hasSelectedResult = _selectedResult != null;
                                if (hasSelectedResult)
                                  _solveRoute(_selectedResult!, travelMode: mode, originLatLng: _fromLatLng);
                              },
                              onLaunchWebsite: _launchWebsite,
                              onClose: _closeDetail,
                              onClearRoute: _clearRoute,
                            ),
                          ),
                        )
                      : const SizedBox.shrink(key: ValueKey('empty_detail')),
                ),
              ),

              // Basemap & Operational Layer Selector Panel
              if (isLayersPanelVisible) ...[
                Positioned.fill(
                  key: const Key('esri_layers_scrim'),
                  child: Semantics(
                    sortKey: const OrdinalSortKey(1.7),
                    button: true,
                    label: 'Close map displays menu',
                    child: GestureDetector(
                      onTap: () => performMapAction(() => setState(() => _showLayersPanel = false)),
                      child: Container(color: const Color(0x80000000)),
                    ),
                  ),
                ),
                EsriMapLayersPanel(
                  runtimeControls: _controls,
                  key: const Key('esri_layers_panel'),
                  config: _config!,
                  currentBasemapType: _currentBasemapType,
                  currentSceneKey: _sceneMode,
                  layerVisible: _layerVisible,
                  layerLoading: _layerLoading,
                  hideSceneSwitcher: _selectedResult != null || _showCategoryList || _showPoiSheet,
                  onSwitchBasemap: _switchBasemap,
                  onSetSceneMode: _setSceneMode,
                  onToggleLayer: _toggleLayer,
                  onClose: () => performMapAction(() => setState(() => _showLayersPanel = false)),
                ),
              ],
            ],
          );
        },
      ),
    );
    // Re-theme the whole map surface so every overlay widget reading
    // Theme.of(context) (search bar, panels, slide-over, legend) follows the
    // dark basemap without restyling each component.
    return Theme(data: isDarkBasemap ? campusMobileDarkTheme : Theme.of(context), child: mapScaffold);
  }
}

// Screenshot-only fixture support. Removed from the repository after the build.
bool _mapGalleryMode = false;
bool _galleryLoading = false;
bool _galleryRetry = false;
Map<String,dynamic> _galleryOptions = {};
_EsriMapState? _mapGalleryState;
final mapGalleryDark = ValueNotifier<bool>(false);
final mapGalleryAccessible = ValueNotifier<bool>(false);
void enableMapGallery() => _mapGalleryMode = true;

const _galleryBuilding = MapSearchResult(name:'Geisel Library',subtitle:'Library · Building',latitude:32.881,longitude:-117.237,address:'9500 Gilman Drive, La Jolla, CA',source:MapSearchSource.building,websiteUrl:'https://library.ucsd.edu');
const _galleryPoi = MapSearchResult(name:'Price Center',subtitle:'Dining and Beverage',latitude:32.879,longitude:-117.236,description:'Campus dining, coffee, shops and student meeting spaces.',source:MapSearchSource.poi,websiteUrl:'https://universitycenters.ucsd.edu');
const _galleryNoWebsite = MapSearchResult(name:'Muir Study Room',subtitle:'Study',latitude:32.880,longitude:-117.240,description:'A quiet study space with tables and seating.',source:MapSearchSource.poi);
const _galleryBare = MapSearchResult(name:'Lecture Hall',subtitle:'Building',latitude:32.879,longitude:-117.239,source:MapSearchSource.building);
const _galleryResults = [_galleryBuilding,_galleryPoi,_galleryNoWebsite,_galleryBare];

class _GalleryStep { const _GalleryStep(this.directionText,this.length); final String directionText; final double length; }
class _GalleryLegend { const _GalleryLegend(this.name); final String name; }

Widget _galleryBackdrop(BasemapType type) {
  final asset = switch(type) {
    BasemapType.defaultMap => 'gallery-map-background.png',
    BasemapType.light => 'light-thumbnail.png',
    BasemapType.dark => 'dark-thumbnail.png',
    BasemapType.satellite => 'satellite-thumbnail.png',
    _ => 'blueprint_thumbnail.png',
  };
  return Stack(fit:StackFit.expand,children:[
    Image.asset('assets/esri_map_assets/$asset',fit:BoxFit.cover),
    if (_galleryOptions['route'] == 'success') CustomPaint(painter:_GalleryRoutePainter()),
    if (_galleryOptions['pins'] == true || _galleryOptions['detail'] != null || _galleryOptions['category'] != null)
      const Align(alignment:Alignment(-.15,-.12),child:Icon(Icons.location_pin,color:Color(0xFF006A96),size:38)),
  ]);
}
class _GalleryRoutePainter extends CustomPainter {
  @override void paint(Canvas canvas,Size size) {
    final p=Path()..moveTo(size.width*.25,size.height*.66)..lineTo(size.width*.25,size.height*.43)..lineTo(size.width*.50,size.height*.43)..lineTo(size.width*.50,size.height*.28);
    canvas.drawPath(p,Paint()..color=const Color(0xFF0074D9)..strokeWidth=5..style=PaintingStyle.stroke..strokeJoin=StrokeJoin.round);
  }
  @override bool shouldRepaint(covariant CustomPainter oldDelegate)=>false;
}
Envelope? _galleryEnvelope() {
  final view = _galleryOptions['view'];
  if (view=='none') return Envelope.fromXY(xMin:-117.20,yMin:32.85,xMax:-117.19,yMax:32.86,spatialReference:SpatialReference.wgs84);
  if (view=='partial') return Envelope.fromXY(xMin:-117.238,yMin:32.878,xMax:-117.235,yMax:32.882,spatialReference:SpatialReference.wgs84);
  return null;
}

extension _GalleryCapture on _EsriMapState {
  Widget _galleryFallback() {
    final kind=_galleryOptions['fallback'] as String;
    final message=switch(kind) {
      'disabled'=>'The interactive map is currently unavailable. Search is still available below.',
      'configuration'=>'Map configuration could not load. Search is still available below.',
      'rendering'=>'Map could not display. Please try again.',
      _=>'Map is taking longer than expected. Try again.',
    };
    return EsriMapFallback(
      key:ValueKey(_galleryOptions['id']),message:message,
      initialQuery:_galleryOptions['query'] as String? ?? '',
      initialResults:_galleryOptions['results']==true ? _galleryResults : const [],
      isRetryPending:_galleryOptions['retry']==true,
      onRetry:(){},
      search: (_) async {
        if(_galleryOptions['feedback']=='loading') await Future<void>.delayed(const Duration(minutes:1));
        if(_galleryOptions['feedback']=='search-error') throw StateError('Staged search failure');
        return _galleryOptions['feedback']=='empty' ? const [] : _galleryResults;
      },
      openExternal:(_) async=>false,
    );
  }
}

Widget _galleryCallout(BuildContext context,bool isDark) {
  final kind=_galleryOptions['callout'] as String;
  final result=kind=='building' ? _galleryBuilding : _galleryPoi;
  final dining=<galleryDining.DiningModel>[];
  final parking=<galleryParking.ParkingModel>[];
  final availability=<galleryAvailability.AvailabilityModel?>[];
  if(kind.startsWith('dining')) {
    final hours=kind=='dining-closed'?'Closed-Closed':'08:00-22:00';
    dining.add(galleryDining.DiningModel(name:result.name,address:'',description:'',location:'',paymentFilterTypes:'',paymentOptions:[],regularHours:galleryDining.RegularHours(mon:hours,tue:hours,wed:hours,thu:hours,fri:hours,sat:hours,sun:hours),tel:'')..distance=.4);
  }
  if(kind.startsWith('parking')) {
    final open=kind=='parking-low'?10:kind=='parking-medium'?45:90;
    parking.add(galleryParking.ParkingModel(neighborhood:'Campus',isStructure:true,locationId:'demo',locationName:result.name,locationContext:'',locationProvider:'',availability:kind=='parking-no-data'?{}:{'S':{'Open':open,'Total':100}}));
  }
  if(kind.startsWith('busy')) {
    final percent=kind=='busy-high' ? 0.9 : kind=='busy-medium' ? 0.5 : 0.1;
    availability.add(galleryAvailability.AvailabilityModel(id:1,name:'Campus',subLocations:[galleryAvailability.SubLocations(id:1,name:result.name,percentage:percent,isActive:true,floors:[])]));
  }
  return Positioned(top:250,left:64,right:64,child:Material(elevation:6,color:Theme.of(context).scaffoldBackgroundColor,borderRadius:BorderRadius.circular(10),child:Padding(padding:const EdgeInsets.all(14),child:EsriMapCalloutContent(result:result,detail:kind=='empty'?'':result.address.isNotEmpty?result.address:result.subtitle,isDark:isDark,diningModels:dining,parkingModels:parking,availabilityModels:availability))));
}

Future<String> captureMapGalleryState(String? command) async {
  if(command==null) return 'ready';
  final o=galleryJson.jsonDecode(command) as Map<String,dynamic>;
  if(o['op']=='ready') return _mapGalleryState?.mounted==true ? 'ready':'waiting';
  if(o['op']=='extend') {
    final s=_mapGalleryState!;
    final c=o['poi']==true?s._poiSheetController:s._categorySheetController;
    if(c.isAttached)c.jumpTo((o['size'] as num).toDouble());
    return 'extended';
  }
  final s=_mapGalleryState;
  if(s==null || !s.mounted) return 'waiting';
  s._focusNode.unfocus();s._fromFocusNode.unfocus();s._toFocusNode.unfocus();
  _galleryOptions=o;
  mapGalleryDark.value=o['dark']==true;
  mapGalleryAccessible.value=o['accessible']==true;
  _galleryLoading=o['loading']==true;
  _galleryRetry=o['retry']==true;
  s.setState(() {
    s._config=EsriMapConfigService.instance.cached;
    s._controls=EsriMapRuntimeControls(locationTrackingEnabled:o['locationOff']!=true,alternateBasemapsEnabled:o['alternatesOff']!=true,operationalLayersEnabled:o['layersOff']!=true);
    s._startupError=o['startupError'] as String?;
    s._searchController.text=o['query'] as String? ?? '';
    s._searchResults=o['results']==true?_galleryResults.toList():[];
    s._showResults=o['showResults']==true;
    s._isSearching=o['searching']==true;
    s._matchingPoiClasses=o['classMatches']==true?['Dining and Beverage','Parking']:[];
    s._showSuggestions=o['suggestions']==true;
    s._recentSearches=o['history']==true?List.generate(7,(i)=>_galleryResults[i%4]):[];
    s._mappedResults=o['pins']==true?_galleryResults.toList():[];
    s._showCategoryList=o['category']!=null;
    s._allCategoryResults=o['category']!=null?_galleryResults.toList():[];
    s._activeCategory=o['category']!=null?s._categories.firstWhere((c)=>c.label==o['category']):null;
    s._selectedResult=switch(o['detail']){'building'=>_galleryBuilding,'bare'=>_galleryBare,'no-website'=>_galleryNoWebsite,'poi'=>_galleryPoi,'website-no-host'=>const MapSearchResult(name:'Price Center',subtitle:'Dining and Beverage',latitude:32.879,longitude:-117.236,source:MapSearchSource.poi,description:'Campus dining, shops and student meeting spaces.',websiteUrl:'campus-page'),'long'=>MapSearchResult(name:'Price Center',subtitle:'Dining and Beverage',latitude:32.879,longitude:-117.236,source:MapSearchSource.poi,description:List.filled(12,'Campus dining, shops, meeting rooms and student spaces.').join(' '),websiteUrl:'https://universitycenters.ucsd.edu'),_=>null};
    s._detailSheetMinimized.value=o['minimized']==true;
    s._isRouting=o['route']=='calculating';
    s._hasRoute=o['route']=='success';
    s._routeFailed=o['route']=='failed';
    s._showRouteFields=o['routing']==true;
    s._fromController.text=o['from'] as String? ?? '';
    s._toController.text=o['to'] as String? ?? '';
    s._activeRouteField=o['activeField'] as String?;
    s._fromLatLng=o['fromLocation']==true?(32.878,-117.236):null;
    s._routeTravelTimeMinutes=(o['minutes'] as num?)?.toDouble()??8.2;
    s._routeManeuvers=o['steps']==true?[const _GalleryStep('Start at Location 1',0),const _GalleryStep('Continue north on Library Walk',280),const _GalleryStep('Turn left toward Location 2',60),const _GalleryStep('Arrive at Location 2',0)]:[];
    s._showLayersPanel=o['display']==true;
    s._currentBasemapType=basemapTypeFromKey(o['basemap'] as String? ?? 'defaultMap')??BasemapType.defaultMap;
    s._layerVisible.clear();s._layerLoading.clear();
    for(final key in (o['layers'] as List? ?? []))s._layerVisible[key as String]=true;
    for(final key in (o['layerLoading'] as List? ?? [])){s._layerVisible[key as String]=true;s._layerLoading[key]=true;}
    s._showTransitLegendPanel=o['transit']!=null;
    s._isTransitLegendLoading=o['transit']=='loading';
    s._transitLegend=o['transit']=='ready'?[const _GalleryLegend('Blue Line'),const _GalleryLegend('Mesa South'),const _GalleryLegend('Regents Express')]:[];
    s._transitRouteVisibility.clear();if(o['transitUnchecked']==true)s._transitRouteVisibility['Mesa South']=false;
    s._showMapPointLayerPanel=o['mapPoints']==true;
    s._mapPointResults.clear();
    s._activeMapPointLayerKey=o['poiLayer'] as String?;
    s._showPoiSheet=o['poiLayer']!=null;
    if(s._activeMapPointLayerKey!=null)s._mapPointResults[s._activeMapPointLayerKey!]=_galleryResults.toList();
    s._isLocationActive=o['locationActive']==true;
    s._isLocatingUser=o['locating']==true;
    s._isRecenterActive=o['centerActive']==true;
    s._mapRotation=(o['rotation'] as num?)?.toDouble()??0;
  });
  await Future<void>.delayed(const Duration(milliseconds:80));
  if(o['keyboard']==true && o['fallback']==null){
    if(o['activeField']=='from')s._fromFocusNode.requestFocus();else if(o['activeField']=='to')s._toFocusNode.requestFocus();else s._focusNode.requestFocus();
  }
  if(o['snackbar']!=null)ScaffoldMessenger.of(s.context).showSnackBar(SnackBar(content:Text(o['snackbar'] as String),duration:const Duration(minutes:1)));
  else ScaffoldMessenger.of(s.context).clearSnackBars();
  return _mapGalleryMode ? 'staged' : 'staged';
}
