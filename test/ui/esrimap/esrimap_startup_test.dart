import 'dart:async';

import 'package:arcgis_maps/arcgis_maps.dart' show DrawStatus, LayerViewStatus, LoadStatus;
import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/core/providers/bottom_nav.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_basemaps.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_config.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esrimap.dart'
    show
        EsriMapInitialization,
        EsriMapInitialReadiness,
        EsriMapInitialLayerState,
        EsriMapStartupVisibility,
        EsriMapStartupRetry,
        EsriMapLifecycleCleanup,
        EsriMapOptionalLoads,
        buildEsriMapViewport;
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_viewport.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _config = EsriMapConfig(
  portals: {},
  serviceUrls: {},
  basemaps: {},
  layers: {},
  scenes: {},
  features: FeaturesConfig(aiSearch: false, scenes: false),
  searchCategories: [],
);

class _FakeBasemap {}

class _FakeMap {
  _FakeMap(this.basemap);

  final _FakeBasemap basemap;
  String camera = 'initial campus viewpoint';
}

// Uses the same initialization methods as the screen, with SDK-free factories.
class _InitializationProbe with EsriMapInitialization<_FakeMap, _FakeBasemap> {
  _InitializationProbe(this.fetch);

  final Future<EsriMapConfig> Function() fetch;
  int fetches = 0;
  int configurations = 0;
  int successes = 0;
  bool active = true;
  final requestedBasemaps = <BasemapType>[];
  final candidates = <_FakeMap>[];
  final errors = <Object>[];
  void Function(_FakeMap)? configure;

  @override
  bool get isMapInitializationLive => true;

  @override
  bool get isMapConstructionAllowed => isMapInitializationLive && active;

  @override
  Future<EsriMapConfig> fetchMapConfiguration() {
    fetches++;
    return fetch();
  }

  @override
  _FakeBasemap createInitialBasemap(BasemapType type, EsriMapConfig config) {
    requestedBasemaps.add(type);
    return _FakeBasemap();
  }

  @override
  _FakeMap createInitialMap(_FakeBasemap basemap) {
    final candidate = _FakeMap(basemap);
    candidates.add(candidate);
    return candidate;
  }

  @override
  void configureInitialMap(_FakeMap map) {
    configurations++;
    configure?.call(map);
  }

  @override
  void onMapInitializationStarted() {}

  @override
  void onMapConfigurationReceived(EsriMapConfig config) {}

  @override
  void onMapInitializationFailed(Object error) => errors.add(error);

  @override
  void onMapInitializationSucceeded() => successes++;

  @override
  void installMapAuthentication() {}

  @override
  void registerMapListeners(void Function(StreamSubscription<dynamic>) track) {}

  @override
  void configureMapView() {}

  @override
  void assignMapToView(_FakeMap map) {}

  @override
  void onMapAttached() {}

  @override
  void onMapAttachmentFailed(Object error) => errors.add(error);
}

class _AttachmentProbe extends _InitializationProbe {
  _AttachmentProbe(super.fetch);

  bool live = true;
  String? failAt;
  int assignments = 0;
  int locationStarts = 0;
  int cancellations = 0;
  int receivedEvents = 0;
  final log = <String>[];
  final attachedAtAssignment = <bool>[];
  final attachedAtInitializationSuccess = <bool>[];
  final assignedMaps = <_FakeMap>[];
  void Function()? duringSetup;
  void Function()? duringAssignment;
  late final events = StreamController<void>.broadcast(sync: true, onCancel: () => cancellations++);
  late final locations = StreamController<void>.broadcast(sync: true, onCancel: () => cancellations++);

  @override
  bool get isMapInitializationLive => live;

  @override
  void onMapInitializationSucceeded() {
    super.onMapInitializationSucceeded();
    attachedAtInitializationSuccess.add(mapAttached);
  }

  @override
  void installMapAuthentication() {
    log.add('authentication');
    if (failAt == 'authentication') throw StateError('authentication setup failed');
  }

  @override
  void registerMapListeners(void Function(StreamSubscription<dynamic>) track) {
    log.add('listeners');
    track(events.stream.listen((_) => receivedEvents++));
    if (failAt == 'listeners') throw StateError('second listener setup failed');
    track(locations.stream.listen((_) {}));
  }

  @override
  void configureMapView() {
    log.add('view configuration');
    duringSetup?.call();
    if (failAt == 'view configuration') throw StateError('view configuration failed');
  }

  @override
  void assignMapToView(_FakeMap map) {
    assignments++;
    log.add('assignment');
    attachedAtAssignment.add(mapAttached);
    events.add(null); // Model an SDK event emitted synchronously by assignment.
    duringAssignment?.call();
    if (failAt == 'assignment') throw StateError('native assignment failed');
    assignedMaps.add(map);
  }

  @override
  void onMapAttached() {
    log.add('location start');
    locationStarts++;
  }

  Future<void> closeStreams() async {
    await events.close();
    await locations.close();
  }
}

class _ActionProbe extends _AttachmentProbe {
  _ActionProbe(super.fetch);

  bool loading = true;
  bool startupError = false;

  @override
  bool get isMapStartupLoading => loading;

  @override
  bool get hasMapStartupError => startupError;
}

class _FakeStartupResource {
  _FakeStartupResource(this.name);

  final String name;
  LoadStatus status = LoadStatus.notLoaded;
  Object? error;
  Object? synchronousFailure;
  int cancellations = 0;
  final pending = Completer<void>();

  void succeed() {
    status = LoadStatus.loaded;
    pending.complete();
  }

  void fail(Object failure) {
    status = LoadStatus.failedToLoad;
    error = failure;
    pending.completeError(failure);
  }
}

class _ReadinessProbe extends _AttachmentProbe with EsriMapInitialReadiness<_FakeStartupResource> {
  _ReadinessProbe() : super(() => Future.value(_config));

  final mapResource = _FakeStartupResource('map');
  final basemapResource = _FakeStartupResource('default basemap');
  final baseLayers = [_FakeStartupResource('global base'), _FakeStartupResource('campus base')];
  final optionalResource = _FakeStartupResource('optional layer');
  final layerStates = <_FakeStartupResource, EsriMapInitialLayerState?>{};
  final loads = <_FakeStartupResource>[];
  final failures = <Object>[];
  final warnings = <_FakeStartupResource>[];
  int startupChanges = 0;
  int nativeReads = 0;
  DrawStatus drawing = DrawStatus.inProgress;
  Object? geoError;

  @override
  bool get isInitialMapLive => live;

  @override
  bool get isInitialMapAttached => mapAttachmentComplete;

  @override
  List<_FakeStartupResource> get requiredInitialMapResources => [mapResource, basemapResource, ...baseLayers];

  @override
  List<_FakeStartupResource> get requiredInitialMapLayers => baseLayers;

  @override
  LoadStatus initialResourceLoadStatus(_FakeStartupResource resource) {
    nativeReads++;
    return resource.status;
  }

  @override
  Object? initialResourceLoadError(_FakeStartupResource resource) => resource.error;

  @override
  Future<void> loadInitialMapResource(_FakeStartupResource resource) {
    loads.add(resource);
    if (resource.synchronousFailure != null) throw resource.synchronousFailure!;
    resource.status = LoadStatus.loading;
    return resource.pending.future;
  }

  @override
  Future<void> retryInitialMapResource(_FakeStartupResource resource) => throw UnsupportedError('No retry injected');

  @override
  DrawStatus get initialMapDrawStatus => drawing;

  @override
  Object? get initialMapGeoModelError => geoError;

  @override
  EsriMapInitialLayerState? initialLayerViewState(_FakeStartupResource layer) => layerStates[layer];

  @override
  void onInitialMapChanged() => startupChanges++;

  @override
  void onInitialMapFailure(Object error) => failures.add(error);

  @override
  void onInitialMapWarning(_FakeStartupResource layer, Object? error) => warnings.add(layer);

  @override
  bool get isMapStartupLoading => !initialMapReady;

  @override
  bool get hasMapStartupError => initialMapError != null;

  @override
  void onMapAttached() {
    super.onMapAttached();
    observeInitialMap();
  }

  @override
  void onMapAttachmentFailed(Object error) {
    super.onMapAttachmentFailed(error);
    reportInitialMapFailure(error);
  }

  Future<void> attach() async {
    await initializeMap();
    notifyMapViewReady();
  }

  void setUsableState() {
    for (final resource in requiredInitialMapResources) {
      resource.status = LoadStatus.loaded;
    }
    for (final layer in baseLayers) {
      layerStates[layer] = const EsriMapInitialLayerState(status: {LayerViewStatus.active});
    }
    drawing = DrawStatus.completed;
  }
}

Future<void> _flushStartupCompletions() async {
  await Future<void>.delayed(Duration.zero);
}

class _LifecycleBinding extends Fake implements WidgetsBinding {
  _LifecycleBinding(this.currentState);

  AppLifecycleState? currentState;
  final observers = <WidgetsBindingObserver>[];
  int registrations = 0;
  int removals = 0;
  int lifecycleReads = 0;

  @override
  AppLifecycleState? get lifecycleState {
    lifecycleReads++;
    return currentState;
  }

  @override
  void addObserver(WidgetsBindingObserver observer) {
    registrations++;
    observers.add(observer);
  }

  @override
  bool removeObserver(WidgetsBindingObserver observer) {
    removals++;
    return observers.remove(observer);
  }

  void notify(AppLifecycleState state) {
    currentState = state;
    for (final observer in observers.toList()) {
      observer.didChangeAppLifecycleState(state);
    }
  }
}

class _TrackedNavigation extends BottomNavigationBarProvider {
  int additions = 0;
  int removals = 0;
  bool get hasTrackedListeners => hasListeners;

  @override
  void addListener(VoidCallback listener) {
    additions++;
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    removals++;
    super.removeListener(listener);
  }
}

class _VisibilityProbe extends _ReadinessProbe with WidgetsBindingObserver, EsriMapStartupVisibility {
  _VisibilityProbe(this.binding);

  final _LifecycleBinding binding;

  @override
  WidgetsBinding get startupVisibilityBinding => binding;

  @override
  bool get isStartupWaitLive => live;

  @override
  bool get isStartupWaitReady => initialMapReady;

  @override
  bool get hasStartupWaitError => initialMapError != null;

  @override
  void onStartupWaitTimedOut() => reportInitialMapTimeout();

  @override
  void onInitialMapChanged() {
    super.onInitialMapChanged();
    notifyStartupWaitStateChanged();
  }

  @override
  void onMapInitializationStarted() => clearInitialMapFeedback();
}

void _watchVisibility(_VisibilityProbe probe, _TrackedNavigation navigation) {
  probe.initializeStartupVisibility();
  probe.observeStartupNavigation(navigation);
  addTearDown(() async {
    probe.live = false;
    probe.disposeStartupVisibility();
    await probe.closeStreams();
  });
}

class _RetryProbe extends _VisibilityProbe with EsriMapStartupRetry<_FakeStartupResource> {
  _RetryProbe() : super(_LifecycleBinding(AppLifecycleState.resumed));

  Future<EsriMapConfig> Function() configuration = () => Future.value(_config);
  final retryLoads = <_FakeStartupResource>[];
  final retryCompletions = <_FakeStartupResource, Completer<void>>{};
  void Function(_FakeStartupResource)? duringRetryLoad;
  void Function()? changed;
  int retryChanges = 0;
  _FakeStartupResource? failStatusReadFor;

  @override
  LoadStatus initialResourceLoadStatus(_FakeStartupResource resource) {
    if (identical(resource, failStatusReadFor)) throw StateError('SDK status read failed');
    return super.initialResourceLoadStatus(resource);
  }

  @override
  Future<EsriMapConfig> fetchMapConfiguration() {
    fetches++;
    return configuration();
  }

  @override
  void onMapInitializationFailed(Object error) {
    super.onMapInitializationFailed(error);
    reportInitialMapFailure(error);
  }

  @override
  bool get isStartupRetryMapCreated => mapCreated;

  @override
  Future<void> initializeStartupRetryMap() => initializeMap();

  @override
  void attachStartupRetryMap() => retryMapAttachment();

  @override
  void onMapAttached() {
    log.add('location start');
    locationStarts++;
    observeInitialMap(retryFailed: isStartupRetryPending);
  }

  @override
  Future<void> retryInitialMapResource(_FakeStartupResource resource) {
    retryLoads.add(resource);
    resource.status = LoadStatus.loading;
    resource.error = null;
    final completion = Completer<void>();
    retryCompletions[resource] = completion;
    duringRetryLoad?.call(resource);
    return completion.future.then(
      (_) => resource.status = LoadStatus.loaded,
      onError: (Object error) {
        resource.status = LoadStatus.failedToLoad;
        resource.error = error;
        throw error;
      },
    );
  }

  @override
  void onInitialMapChanged() {
    super.onInitialMapChanged();
    notifyStartupRetryStateChanged();
    changed?.call();
  }

  @override
  void onStartupRetryChanged() {
    retryChanges++;
    notifyStartupWaitStateChanged();
    changed?.call();
  }
}

void _watchRetry(_RetryProbe probe, _TrackedNavigation navigation) {
  _watchVisibility(probe, navigation);
  addTearDown(() {
    probe.changed = null;
    probe.live = false;
    probe.disposeStartupRetry();
    for (final resource in probe.loads) {
      if (!resource.pending.isCompleted) resource.pending.complete();
    }
    for (final completion in probe.retryCompletions.values) {
      if (!completion.isCompleted) completion.complete();
    }
  });
}

class _FakeLocationSource {
  final start = Completer<void>();
  int starts = 0;
  int stops = 0;
  bool failStop = false;
}

class _LifecycleProbe with EsriMapLifecycleCleanup<_FakeStartupResource, _FakeLocationSource> {
  bool live = true;
  final loads = <_FakeStartupResource>[];
  final cleanupFailures = <Object>[];

  @override
  bool get isMapLifecycleLive => live;

  @override
  LoadStatus ownedMapResourceStatus(_FakeStartupResource resource) => resource.status;

  @override
  Future<void> startOwnedMapResourceLoad(_FakeStartupResource resource, {required bool retry}) {
    loads.add(resource);
    resource.status = LoadStatus.loading;
    return resource.pending.future;
  }

  @override
  void cancelOwnedMapResource(_FakeStartupResource resource) => resource.cancellations++;

  @override
  Future<void> startMapLocationSource(_FakeLocationSource source) {
    source.starts++;
    return source.start.future;
  }

  @override
  Future<void> stopMapLocationSource(_FakeLocationSource source) async {
    source.stops++;
    if (source.failStop) throw StateError('location stop failed');
  }

  @override
  void logMapCleanupFailure(Object error) => cleanupFailures.add(error);
}

class _RetainedRetryMap extends StatefulWidget {
  const _RetainedRetryMap();

  @override
  State<_RetainedRetryMap> createState() => _RetainedRetryMapState();
}

class _RetainedRetryMapState extends State<_RetainedRetryMap> {
  String camera = 'user camera';

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

class _OptionalProbe extends _LifecycleProbe with EsriMapOptionalLoads<_FakeStartupResource, _FakeStartupResource> {
  bool ready = false;
  bool alternates = true;
  bool operations = true;
  final disabledLayers = <String>{};
  final constructions = <String>[];
  final addedLayers = <_FakeStartupResource>[];
  final selections = <BasemapType>[];
  final optionalErrors = <String>[];
  final releasedBasemaps = <_FakeStartupResource>[];
  final detachedLayers = <_FakeStartupResource>[];
  final selectedLayers = <String>{};
  final retries = <_FakeStartupResource>[];
  final retryAttempts = <_FakeStartupResource, Completer<void>>{};
  final basemapFactories = <BasemapType, Future<_FakeStartupResource> Function()>{};
  final layerFactories = <String, Future<List<_FakeStartupResource?>> Function()>{};
  final basemapCache = <BasemapType, _FakeStartupResource>{};
  final layerCache = <String, List<_FakeStartupResource?>>{};
  BasemapType selected = BasemapType.defaultMap;

  @override
  bool get isOptionalMapLive => live;
  @override
  bool get isOptionalMapReady => ready;
  @override
  bool get optionalBasemapsEnabled => alternates;
  @override
  bool get optionalOperationalLayersEnabled => operations;
  @override
  bool isOptionalLayerEnabled(String key) => !disabledLayers.contains(key);
  @override
  Map<BasemapType, _FakeStartupResource> get optionalBasemapCache => basemapCache;
  @override
  Map<String, List<_FakeStartupResource?>> get optionalLayerCache => layerCache;
  @override
  BasemapType get selectedOptionalBasemap => selected;
  @override
  void releaseOptionalBasemap(_FakeStartupResource basemap) => releasedBasemaps.add(basemap);
  @override
  void detachOptionalLayer(_FakeStartupResource layer) => detachedLayers.add(layer);
  @override
  bool isOptionalLayerSelected(String key) => selectedLayers.contains(key);
  @override
  Future<_FakeStartupResource> constructOptionalBasemap(BasemapType type) {
    constructions.add(type.name);
    return basemapFactories[type]?.call() ?? Future.value(_FakeStartupResource(type.name));
  }

  @override
  Future<List<_FakeStartupResource?>> constructOptionalLayers(String key) {
    constructions.add(key);
    return layerFactories[key]!();
  }

  @override
  LoadStatus optionalBasemapLoadStatus(_FakeStartupResource basemap) => basemap.status;
  @override
  LoadStatus optionalLayerLoadStatus(_FakeStartupResource layer) => layer.status;

  @override
  Future<void> loadOptionalBasemap(_FakeStartupResource basemap) =>
      loadOwnedMapResource(basemap, retry: basemap.status == LoadStatus.failedToLoad);
  @override
  Future<void> loadOptionalLayer(_FakeStartupResource layer) =>
      loadOwnedMapResource(layer, retry: layer.status == LoadStatus.failedToLoad);
  @override
  Future<void> startOwnedMapResourceLoad(_FakeStartupResource resource, {required bool retry}) {
    if (!retry) return super.startOwnedMapResourceLoad(resource, retry: retry);
    retries.add(resource);
    resource.status = LoadStatus.loading;
    final attempt = Completer<void>();
    retryAttempts[resource] = attempt;
    return attempt.future;
  }

  @override
  void attachOptionalLayer(_FakeStartupResource layer) => addedLayers.add(layer);
  @override
  void assignOptionalBasemap(BasemapType type, _FakeStartupResource basemap) {
    selected = type;
    selections.add(type);
  }

  @override
  void onOptionalMapFailure(String key, Object error, {required bool userInitiated}) =>
      optionalErrors.add('$key:$userInitiated');
}

void main() {
  group('Esri optional loads', () {
    test('basemap switching retains only default and current, and disabled layers detach and reload', () async {
      final probe = _OptionalProbe()..ready = true;
      final base = _FakeStartupResource('default')..status = LoadStatus.loaded;
      probe.basemapCache[BasemapType.defaultMap] = base;
      for (final type in [BasemapType.dark, BasemapType.satellite, BasemapType.blueprint]) {
        final resource = _FakeStartupResource(type.name)..status = LoadStatus.loaded;
        probe.basemapCache[type] = resource;
        await probe.selectOptionalBasemap(type);
        expect(probe.basemapCache.keys, unorderedEquals([BasemapType.defaultMap, type]));
      }
      expect(probe.releasedBasemaps.map((resource) => resource.name), ['dark', 'satellite']);
      final layer = _FakeStartupResource('transit')..status = LoadStatus.loaded;
      probe.layerFactories['transit'] = () async => [layer];
      await probe.ensureOptionalLayers('transit');
      probe.releaseOptionalLayers('transit');
      expect(probe.detachedLayers, [layer]);
      expect(probe.layerCache, isEmpty);
      await probe.ensureOptionalLayers('transit');
      expect(probe.addedLayers, [layer, layer]);
    });

    test('pressure preserves visible layers and invalidates late optional construction', () async {
      final probe = _OptionalProbe()..ready = true;
      final visible = _FakeStartupResource('visible')..status = LoadStatus.loaded;
      final hidden = _FakeStartupResource('hidden')..status = LoadStatus.loaded;
      probe.layerCache.addAll({
        'visible': [visible],
        'hidden': [hidden],
      });
      probe.selectedLayers.add('visible');
      final construction = Completer<List<_FakeStartupResource?>>();
      probe.layerFactories['late'] = () => construction.future;
      final pending = probe.ensureOptionalLayers('late');
      final error = expectLater(pending, throwsStateError);
      await _flushStartupCompletions();
      probe.evictUnusedOptionalResources();
      construction.complete([_FakeStartupResource('late')]);
      await error;
      expect(probe.layerCache.keys, ['visible']);
      expect(probe.detachedLayers, [hidden]);
      expect(probe.addedLayers, isEmpty);
    });

    test('readiness alone does not construct optional resources and disabled selections do no work', () async {
      final probe = _OptionalProbe()..ready = true;
      await _flushStartupCompletions();
      expect(probe.constructions, isEmpty);
      expect(probe.loads, isEmpty);
      probe.alternates = false;
      await probe.selectOptionalBasemap(BasemapType.dark);
      probe.operations = false;
      await expectLater(probe.ensureOptionalLayers('transit'), throwsStateError);
      probe.operations = true;
      probe.disabledLayers.add('transit');
      await expectLater(probe.ensureOptionalLayers('transit'), throwsStateError);
      expect(probe.constructions, isEmpty);
    });

    test('at most two optional selections load together and a failure releases a queued selection', () async {
      final probe = _OptionalProbe()..ready = true;
      final dark = _FakeStartupResource('dark');
      final satellite = _FakeStartupResource('satellite');
      final transit = _FakeStartupResource('transit');
      probe.basemapCache.addAll({BasemapType.dark: dark, BasemapType.satellite: satellite});
      probe.layerFactories['transit'] = () async => [transit];
      final older = probe.selectOptionalBasemap(BasemapType.dark);
      final newer = probe.selectOptionalBasemap(BasemapType.satellite);
      final queued = probe.ensureOptionalLayers('transit');
      await _flushStartupCompletions();
      expect(probe.loads, [dark, satellite]);
      expect(probe.constructions, isEmpty);
      dark.fail(StateError('style unavailable'));
      await older;
      await _flushStartupCompletions();
      expect(probe.loads, [dark, satellite, transit]);
      satellite.succeed();
      transit.succeed();
      await newer;
      expect(await queued, [transit]);
      expect(probe.selections, [BasemapType.satellite]);
      expect(probe.optionalErrors, isEmpty);
    });

    test('selections share construction and pending basemap metadata, then retry failed metadata', () async {
      final probe = _OptionalProbe()..ready = true;
      final construction = Completer<_FakeStartupResource>();
      probe.basemapFactories[BasemapType.dark] = () => construction.future;
      final first = probe.selectOptionalBasemap(BasemapType.dark);
      final second = probe.selectOptionalBasemap(BasemapType.dark);
      await _flushStartupCompletions();
      expect(probe.constructions.where((key) => key == 'dark'), hasLength(1));
      final dark = _FakeStartupResource('dark');
      construction.complete(dark);
      await _flushStartupCompletions();
      expect(probe.loads.where((resource) => identical(resource, dark)), hasLength(1));
      expect(probe.selections, isEmpty);
      dark.fail(StateError('style unavailable'));
      await Future.wait([first, second]);
      expect(probe.selected, BasemapType.defaultMap);
      expect(probe.basemapCache[BasemapType.dark], same(dark));
      expect(probe.optionalErrors.where((key) => key == 'dark:true'), hasLength(1));
      final retry = probe.selectOptionalBasemap(BasemapType.dark);
      await _flushStartupCompletions();
      expect(probe.retries, [dark]);
      expect(probe.constructions.where((key) => key == 'dark'), hasLength(1));
      dark.status = LoadStatus.loaded;
      probe.retryAttempts[dark]!.complete();
      await retry;
      expect(probe.selections, [BasemapType.dark]);
      final reconstruction = _OptionalProbe()..ready = true;
      reconstruction.basemapFactories[BasemapType.satellite] = () => Future.error(StateError('construction failed'));
      await reconstruction.selectOptionalBasemap(BasemapType.satellite);
      expect(reconstruction.basemapCache.containsKey(BasemapType.satellite), isFalse);
      final recovered = _FakeStartupResource('recovered satellite');
      reconstruction.basemapFactories[BasemapType.satellite] = () async => recovered;
      final reconstruct = reconstruction.selectOptionalBasemap(BasemapType.satellite);
      await _flushStartupCompletions();
      recovered.succeed();
      await reconstruct;
      expect(reconstruction.constructions, ['satellite', 'satellite']);
      expect(reconstruction.selections, [BasemapType.satellite]);
      probe.live = false;
      probe.disposeMapLifecycle();
      for (final resource in probe.loads.where((resource) => !resource.pending.isCompleted)) {
        resource.succeed();
      }
      await _flushStartupCompletions();
    });

    test('latest selection wins including reselecting the displayed type and stale errors are suppressed', () async {
      final probe = _OptionalProbe()..ready = true;
      final dark = _FakeStartupResource('dark');
      final satellite = _FakeStartupResource('satellite');
      probe.basemapCache.addAll({BasemapType.dark: dark, BasemapType.satellite: satellite});
      final older = probe.selectOptionalBasemap(BasemapType.dark);
      final newer = probe.selectOptionalBasemap(BasemapType.satellite);
      await _flushStartupCompletions();
      satellite.succeed();
      await newer;
      dark.succeed();
      await older;
      expect(probe.selections, [BasemapType.satellite]);
      final staleDark = _FakeStartupResource('stale dark');
      probe.basemapCache[BasemapType.dark] = staleDark;
      final pending = probe.selectOptionalBasemap(BasemapType.dark);
      await _flushStartupCompletions();
      await probe.selectOptionalBasemap(BasemapType.satellite);
      staleDark.fail(StateError('stale dark failure'));
      await pending;
      expect(probe.selections, [BasemapType.satellite]);
      expect(probe.optionalErrors, isEmpty);
      final blueprint = _FakeStartupResource('blueprint');
      probe.basemapCache[BasemapType.blueprint] = blueprint;
      final pendingBlueprint = probe.selectOptionalBasemap(BasemapType.blueprint);
      await _flushStartupCompletions();
      await probe.selectOptionalBasemap(BasemapType.satellite);
      blueprint.succeed();
      await pendingBlueprint;
      expect(probe.selections, [BasemapType.satellite]);
    });

    test('layer activations share construction and loading and attach each instance once', () async {
      final probe = _OptionalProbe()
        ..ready = true
        ..alternates = false;
      final construction = Completer<List<_FakeStartupResource?>>();
      probe.layerFactories['transit'] = () => construction.future;
      final activation = probe.ensureOptionalLayers('transit');
      await _flushStartupCompletions();
      expect(probe.constructions, ['transit']);
      final layer = _FakeStartupResource('transit line');
      construction.complete([layer]);
      await _flushStartupCompletions();
      expect(probe.addedLayers, [layer]);
      expect(probe.loads, [layer]);
      final repeated = probe.ensureOptionalLayers('transit');
      layer.succeed();
      expect(await activation, [layer]);
      expect(await repeated, [layer]);
      expect(await probe.ensureOptionalLayers('transit'), [layer]);
      expect(probe.addedLayers, [layer]);
      expect(probe.loads, [layer]);
    });

    test('invalid layer construction clears attempts, valid metadata retries, and removal blocks late work', () async {
      final probe = _OptionalProbe()..ready = true;
      for (final invalid in <List<_FakeStartupResource?>>[
        [],
        [null],
        [_FakeStartupResource('partial'), null],
      ]) {
        probe.layerFactories['invalid'] = () async => invalid;
        await expectLater(probe.ensureOptionalLayers('invalid'), throwsStateError);
        expect(probe.layerCache.containsKey('invalid'), isFalse);
        expect(probe.addedLayers, isEmpty);
        expect(probe.loads, isEmpty);
      }
      probe.layerFactories['invalid'] = () => Future.error(StateError('temporary map failed'));
      await expectLater(probe.ensureOptionalLayers('invalid'), throwsStateError);
      final valid = _FakeStartupResource('valid');
      probe.layerFactories['invalid'] = () async => [valid];
      final load = probe.ensureOptionalLayers('invalid');
      await _flushStartupCompletions();
      valid.fail(StateError('metadata failed'));
      await expectLater(load, throwsStateError);
      expect(probe.layerCache['invalid'], [valid]);
      final retry = probe.ensureOptionalLayers('invalid');
      await _flushStartupCompletions();
      expect(probe.retries, [valid]);
      valid.status = LoadStatus.loaded;
      probe.retryAttempts[valid]!.complete();
      expect(await retry, [valid]);
      expect(probe.addedLayers, [valid]);
      final lateConstruction = Completer<List<_FakeStartupResource?>>();
      probe.layerFactories['late'] = () => lateConstruction.future;
      final late = probe.ensureOptionalLayers('late');
      final lateError = expectLater(late, throwsStateError);
      final lateBasemap = _FakeStartupResource('late basemap');
      probe.basemapCache[BasemapType.dark] = lateBasemap;
      final selection = probe.selectOptionalBasemap(BasemapType.dark);
      await _flushStartupCompletions();
      probe.live = false;
      probe.disposeMapLifecycle();
      lateConstruction.complete([_FakeStartupResource('must not load')]);
      lateBasemap.succeed();
      await lateError;
      await selection;
      expect(probe.layerCache.containsKey('late'), isFalse);
      expect(probe.loads.map((resource) => resource.name), isNot(contains('must not load')));
      expect(probe.selections, isEmpty);
      expect(probe.optionalErrors, isEmpty);
      final count = probe.constructions.length;
      await expectLater(probe.ensureOptionalLayers('late'), throwsStateError);
      expect(probe.constructions, hasLength(count));
    });
  });
  group('Esri owned lifecycle cleanup', () {
    test('invalidated portal work cannot construct a native map or layer after its load completes', () async {
      final probe = _LifecycleProbe();
      var allowed = true;
      final portal = _FakeStartupResource('portal');
      var constructions = 0;
      final pending = probe.buildOwnedPortalLayers<_FakeStartupResource>(
        portalItem: portal,
        shouldContinue: () => allowed,
        isWebMap: (_) => true,
        createMap: (_) {
          constructions++;
          return _FakeStartupResource('temporary map');
        },
        detachLayers: (_) => [],
        createLayer: (_) {
          constructions++;
          return _FakeStartupResource('layer');
        },
      );
      allowed = false;
      portal.succeed();
      expect(await pending, isEmpty);
      expect(constructions, 0);
    });

    test('pending owned loads share attempts, settled loads leave tracking, and disposal cancels once', () async {
      final probe = _LifecycleProbe();
      final pending = _FakeStartupResource('pending map');
      final settled = _FakeStartupResource('loaded basemap');
      final first = probe.loadOwnedMapResource(pending);
      expect(probe.loadOwnedMapResource(pending), same(first));
      final completed = probe.loadOwnedMapResource(settled);
      expect(probe.ownedMapResourceCount, 2);
      settled.succeed();
      await completed;
      expect(probe.ownedMapResourceCount, 1);
      probe.live = false;
      probe.disposeMapLifecycle();
      probe.disposeMapLifecycle();
      expect(pending.cancellations, 1);
      expect(settled.cancellations, 0);
      expect(probe.ownedMapResourceCount, 0);
      pending.pending.complete();
      await first;
      expect(probe.loads, [pending, settled]);
    });

    test(
      'implicit map, basemap, layer, and portal loads are owned before attachment and reject new loads after removal',
      () async {
        final probe = _LifecycleProbe();
        final resources = ['map', 'basemap', 'base layer', 'portal item'].map(_FakeStartupResource.new).toList();
        for (final resource in resources) {
          probe.trackOwnedMapResource(resource);
          resource.status = LoadStatus.loading; // Native assignment starts these implicitly.
        }
        final unloaded = _FakeStartupResource('not started');
        final loaded = _FakeStartupResource('settled implicit layer')..status = LoadStatus.loaded;
        probe.trackOwnedMapResource(unloaded);
        probe.trackOwnedMapResource(loaded);
        probe.pruneOwnedMapResources();
        expect(probe.ownedMapResourceCount, 5);
        probe.live = false;
        probe.disposeMapLifecycle();
        expect(resources.map((resource) => resource.cancellations), everyElement(1));
        expect(unloaded.cancellations, 0);
        expect(loaded.cancellations, 0);
        final late = _FakeStartupResource('late load');
        await expectLater(probe.loadOwnedMapResource(late), throwsStateError);
        probe.trackOwnedMapResource(late);
        expect(probe.loads, isEmpty);
        expect(probe.ownedMapResourceCount, 0);
      },
    );

    test(
      'disposal during portal or temporary-map loading cancels the captured resource and prevents later construction',
      () async {
        for (final disposeAt in ['portal', 'temporary map']) {
          final probe = _LifecycleProbe();
          final portal = _FakeStartupResource('portal');
          final tempMap = _FakeStartupResource('temporary map');
          var creations = 0;
          var detachments = 0;
          final result = probe.buildOwnedPortalLayers<String>(
            portalItem: portal,
            isWebMap: (_) => true,
            createMap: (_) {
              creations++;
              return tempMap;
            },
            detachLayers: (_) {
              detachments++;
              return ['owned layer'];
            },
            createLayer: (_) => 'feature layer',
          );
          expect(probe.loads, [portal]);
          if (disposeAt == 'temporary map') {
            portal.succeed();
            await _flushStartupCompletions();
            expect(probe.loads, [portal, tempMap]);
          }
          probe.live = false;
          probe.disposeMapLifecycle();
          if (disposeAt == 'portal') {
            expect(portal.cancellations, 1);
            portal.succeed();
          } else {
            expect(tempMap.cancellations, 1);
            tempMap.succeed();
          }
          expect(await result, isEmpty);
          expect(creations, disposeAt == 'portal' ? 0 : 1);
          expect(detachments, 0);
        }
      },
    );

    testWidgets('replacement and disposal stop captured sources again after late starts, even after timeout', (
      tester,
    ) async {
      final probe = _LifecycleProbe();
      final first = _FakeLocationSource();
      final start = probe.startOwnedLocationSource(first);
      expect(first.starts, 1);
      expect(probe.startOwnedLocationSource(first), same(start));
      final timeout = expectLater(start.timeout(const Duration(seconds: 5)), throwsA(isA<TimeoutException>()));
      await tester.pump(const Duration(seconds: 5));
      await timeout;
      final replacement = _FakeLocationSource();
      final replacementStart = probe.startOwnedLocationSource(replacement);
      await tester.pump();
      expect(first.stops, 1);
      first.start.complete();
      await tester.pump();
      expect(first.stops, 2, reason: 'Stopping before the original start completes is not sufficient.');
      replacement.failStop = true;
      probe.live = false;
      probe.disposeMapLifecycle();
      await tester.pump();
      expect(replacement.stops, 1);
      replacement.start.complete();
      await replacementStart;
      await tester.pump();
      expect(replacement.stops, 2);
      expect(probe.cleanupFailures, hasLength(2));
      final late = _FakeLocationSource();
      await probe.startOwnedLocationSource(late);
      expect(late.starts, 0);
    });

    testWidgets('removed startup cancels listeners and retry waits and late completions perform no native reads', (
      tester,
    ) async {
      final probe = _RetryProbe();
      final navigation = _TrackedNavigation()..currentIndex = NavigatorConstants.MAP_TAB;
      addTearDown(navigation.dispose);
      _watchRetry(probe, navigation);
      await probe.attach();
      await tester.pump(const Duration(seconds: 20));
      final retry = probe.retryStartup();
      expect(probe.isStartupRetryPending, isTrue);
      final changes = probe.startupChanges;
      final reads = probe.nativeReads;
      probe.live = false;
      probe.disposeStartupRetry();
      probe.disposeStartupVisibility();
      probe.disposeMapAttachment();
      await retry;
      expect(probe.cancellations, 2);
      expect(probe.binding.observers, isEmpty);
      expect(navigation.hasTrackedListeners, isFalse);
      final events = probe.receivedEvents;
      probe.events.add(null);
      expect(probe.receivedEvents, events);
      for (final resource in probe.loads) {
        resource.succeed();
      }
      await tester.pump();
      probe.notifyInitialMapStateChanged();
      probe.observeInitialMap();
      expect(probe.startupChanges, changes);
      expect(probe.nativeReads, reads);
      expect(probe.pendingInitialMapLoadCount, 0);
    });
  });

  group('Esri retained startup retry', () {
    testWidgets('configuration retry is shared and later attachment retry retains the constructed map', (tester) async {
      final probe = _RetryProbe();
      final navigation = _TrackedNavigation()..currentIndex = NavigatorConstants.MAP_TAB;
      addTearDown(navigation.dispose);
      _watchRetry(probe, navigation);
      probe.configuration = () => Future.error(StateError('configuration unavailable'));
      probe.notifyMapViewReady();
      await probe.initializeMap();
      expect(probe.mapCreated, isFalse);
      expect(probe.initialMapError, isNotNull);

      final config = Completer<EsriMapConfig>();
      probe.configuration = () => config.future;
      probe.failAt = 'assignment';
      final retry = probe.retryStartup();
      expect(probe.isStartupRetryPending, isTrue);
      expect(probe.initialMapError, isNull);
      expect(probe.retryStartup(), same(retry));
      expect(probe.fetches, 2);
      config.complete(_config);
      await tester.pump();
      await retry;
      expect(probe.isStartupRetryPending, isFalse);
      expect(probe.initialMapError, isNotNull);
      expect(probe.mapCreated, isTrue);
      expect(probe.mapAttached, isFalse);
      expect(probe.cancellations, 2);

      final map = probe.constructedMap!..camera = 'retained after attachment failure';
      probe.failAt = null;
      probe.setUsableState();
      probe.mapResource.status = LoadStatus.failedToLoad;
      final reattachment = probe.retryStartup();
      expect(probe.isStartupRetryPending, isTrue);
      expect(probe.retryLoads, [probe.mapResource]);
      probe.retryCompletions[probe.mapResource]!.complete();
      await tester.pump();
      await reattachment;
      expect(probe.initialMapReady, isTrue);
      expect(probe.initialMapError, isNull);
      expect(probe.constructedMap, same(map));
      expect(map.camera, 'retained after attachment failure');
      expect(probe.fetches, 2, reason: 'An existing map retries attachment without fetching or reconstructing.');
      expect(probe.candidates, hasLength(1));
      expect(probe.assignedMaps, [same(map)]);
      expect(probe.locationStarts, 1);
      final events = probe.receivedEvents;
      probe.events.add(null);
      expect(probe.receivedEvents, events + 1);
    });

    testWidgets('only failed required resources retry and synchronous SDK events do not end the retry early', (
      tester,
    ) async {
      final probe = _RetryProbe();
      final navigation = _TrackedNavigation()..currentIndex = NavigatorConstants.MAP_TAB;
      addTearDown(navigation.dispose);
      _watchRetry(probe, navigation);
      probe.setUsableState();
      final failed = [probe.mapResource, probe.basemapResource, probe.baseLayers.last];
      for (final resource in failed) {
        resource.status = LoadStatus.failedToLoad;
        resource.error = StateError('${resource.name} unavailable');
      }
      probe.optionalResource.status = LoadStatus.failedToLoad;
      await probe.attach();
      final map = probe.constructedMap!..camera = 'retained retry camera';
      probe.duringRetryLoad = (_) {
        probe.notifyInitialMapStateChanged();
        expect(probe.initialMapError, isNull, reason: 'Other queued retries still expose their old failed status.');
        expect(probe.isStartupRetryPending, isTrue);
      };
      final retry = probe.retryStartup();
      expect(probe.isStartupRetryPending, isTrue);
      expect(probe.retryStartup(), same(retry));
      expect(probe.retryLoads, failed);
      expect(probe.loads, isEmpty);
      expect(probe.pendingInitialMapLoadCount, 3);
      expect(probe.fetches, 1);
      expect(probe.assignments, 1);

      // Current SDK success may precede all three retry futures.
      probe.setUsableState();
      probe.notifyInitialMapStateChanged();
      await retry;
      expect(probe.isStartupRetryPending, isFalse);
      expect(probe.initialMapReady, isTrue);
      expect(probe.pendingInitialMapLoadCount, 3);
      expect(probe.constructedMap, same(map));
      expect(map.camera, 'retained retry camera');
      for (final completion in probe.retryCompletions.values) {
        completion.completeError(StateError('late retry failure after usable SDK state'));
      }
      await tester.pump();
      expect(probe.initialMapReady, isTrue);
      expect(probe.initialMapError, isNull);
      expect(probe.pendingInitialMapLoadCount, 0);

      final unstarted = _RetryProbe();
      _watchRetry(unstarted, navigation);
      unstarted.setUsableState();
      unstarted.mapResource.status = LoadStatus.failedToLoad;
      unstarted.basemapResource.status = LoadStatus.failedToLoad;
      await unstarted.attach();
      unstarted.failStatusReadFor = unstarted.basemapResource;
      await unstarted.retryStartup();
      expect(unstarted.initialMapError, isNotNull);
      expect(unstarted.pendingInitialMapLoadCount, 0, reason: 'A failed status read must release unstarted attempts.');
      expect(unstarted.retryLoads, isEmpty);
      unstarted.failStatusReadFor = null;
      final recovered = unstarted.retryStartup();
      expect(unstarted.isStartupRetryPending, isTrue);
      expect(unstarted.retryLoads, [unstarted.mapResource, unstarted.basemapResource]);
      unstarted.setUsableState();
      unstarted.notifyInitialMapStateChanged();
      await recovered;
    });

    testWidgets('Reload is released on visible timeout while pending SDK loads and the map child are retained', (
      tester,
    ) async {
      final probe = _RetryProbe();
      final navigation = _TrackedNavigation()..currentIndex = NavigatorConstants.MAP_TAB;
      addTearDown(navigation.dispose);
      _watchRetry(probe, navigation);
      await probe.attach();
      await tester.pump(const Duration(seconds: 20));
      expect(probe.initialMapTimedOut, isTrue);
      Future<void>? retry;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, rebuild) {
              probe.changed = () => rebuild(() {});
              return Scaffold(
                body: Stack(
                  fit: StackFit.expand,
                  children: [
                    buildEsriMapViewport(
                      mapBuilder: (_) => const _RetainedRetryMap(),
                      sceneIndex: 0,
                      onPointerDown: (_) {},
                      errorMessage: probe.initialMapError,
                      onRetry: () => retry = probe.retryStartup(),
                      isRetryPending: probe.isStartupRetryPending,
                      isActiveTab: true,
                      isMapAttached: probe.mapAttached,
                      isLoading: !probe.initialMapReady,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
      await tester.pump();
      final mapState = tester.state<_RetainedRetryMapState>(find.byType(_RetainedRetryMap));
      final reload = tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed!;
      await tester.tap(find.text('Reload'));
      expect(probe.isStartupRetryPending, isTrue);
      final firstRetry = retry!;
      reload(); // A captured callback must also deduplicate taps.
      expect(retry, same(firstRetry));
      await tester.pump();
      expect(tester.widget<EsriMapViewport>(find.byType(EsriMapViewport)).isRetryPending, isTrue);
      expect(probe.loads, hasLength(4));
      expect(probe.retryLoads, isEmpty);
      await tester.pump(const Duration(seconds: 20));
      await firstRetry;
      expect(probe.isStartupRetryPending, isFalse);
      expect(probe.initialMapTimedOut, isTrue);
      expect(probe.pendingInitialMapLoadCount, 4);
      expect(tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed, isNotNull);
      expect(tester.state(find.byType(_RetainedRetryMap)), same(mapState));
      expect(mapState.camera, 'user camera');

      await tester.tap(find.text('Reload'));
      final secondRetry = retry!;
      navigation.currentIndex = NavigatorConstants.HOME_TAB;
      await tester.pump(const Duration(minutes: 1));
      expect(probe.isStartupRetryPending, isTrue);
      expect(probe.initialMapError, isNull);
      navigation.currentIndex = NavigatorConstants.MAP_TAB;
      probe.binding.notify(AppLifecycleState.paused);
      await tester.pump(const Duration(minutes: 1));
      expect(probe.isStartupRetryPending, isTrue);
      probe.binding.notify(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 19));
      expect(probe.isStartupRetryPending, isTrue);
      await tester.pump(const Duration(seconds: 1));
      await secondRetry;
      expect(probe.isStartupRetryPending, isFalse);
      expect(probe.loads, hasLength(4));
      expect(probe.fetches, 1);
      expect(probe.assignments, 1);
      expect(tester.state(find.byType(_RetainedRetryMap)), same(mapState));
      probe.changed = null;
    });

    testWidgets('drawing retry observes loaded resources and failures or disposal release the independent wait', (
      tester,
    ) async {
      final probe = _RetryProbe();
      final navigation = _TrackedNavigation()..currentIndex = NavigatorConstants.MAP_TAB;
      addTearDown(navigation.dispose);
      _watchRetry(probe, navigation);
      probe.setUsableState();
      probe.drawing = DrawStatus.inProgress;
      await probe.attach();
      await tester.pump(const Duration(seconds: 20));
      final retry = probe.retryStartup();
      expect(probe.isStartupRetryPending, isTrue);
      expect(probe.initialMapError, isNull);
      expect(probe.retryLoads, isEmpty);
      expect(probe.loads, isEmpty);
      probe.drawing = DrawStatus.completed;
      probe.notifyInitialMapStateChanged();
      await retry;
      expect(probe.initialMapReady, isTrue);
      expect(probe.isStartupRetryPending, isFalse);

      final failed = _RetryProbe();
      _watchRetry(failed, navigation);
      failed.setUsableState();
      failed.mapResource.status = LoadStatus.failedToLoad;
      await failed.attach();
      final failedRetry = failed.retryStartup();
      expect(failed.isStartupRetryPending, isTrue);
      failed.retryCompletions[failed.mapResource]!.completeError(StateError('retry unavailable'));
      await tester.pump();
      await failedRetry;
      expect(failed.isStartupRetryPending, isFalse);
      expect(failed.initialMapError, contains('could not load'));
      final removedRetry = failed.retryStartup();
      expect(failed.isStartupRetryPending, isTrue);
      final changes = failed.startupChanges;
      final retryChanges = failed.retryChanges;
      final reads = failed.nativeReads;
      failed.live = false;
      failed.disposeStartupVisibility();
      failed.disposeStartupRetry();
      await removedRetry;
      failed.retryCompletions[failed.mapResource]!.complete();
      failed.notifyInitialMapStateChanged();
      failed.observeInitialMap();
      await tester.pump();
      expect(failed.isStartupRetryPending, isFalse);
      expect(failed.startupChanges, changes);
      expect(failed.retryChanges, retryChanges);
      expect(failed.nativeReads, reads);
    });

    testWidgets('loaded rendering failures remain errors and disclose unavailable rendering recovery on Reload', (
      tester,
    ) async {
      final metadata = _RetryProbe();
      final metadataNavigation = _TrackedNavigation()..currentIndex = NavigatorConstants.MAP_TAB;
      addTearDown(metadataNavigation.dispose);
      _watchRetry(metadata, metadataNavigation);
      metadata.setUsableState();
      metadata.mapResource.status = LoadStatus.failedToLoad;
      metadata.geoError = StateError('rendering unavailable while metadata failed');
      await metadata.attach();
      await metadata.retryStartup();
      expect(metadata.retryLoads, [metadata.mapResource]);
      expect(metadata.initialMapError, contains('could not display'));
      expect(
        metadata.initialMapError,
        isNot(contains('Rendering recovery is unavailable')),
        reason: 'Failed metadata still has a supported retry path.',
      );
      metadata.retryCompletions[metadata.mapResource]!.complete();
      await tester.pump();
      await metadata.retryStartup();
      expect(metadata.initialMapError, contains('Rendering recovery is unavailable'));

      for (final kind in ['geo-model', 'layer-view']) {
        final probe = _RetryProbe();
        final navigation = _TrackedNavigation()..currentIndex = NavigatorConstants.MAP_TAB;
        addTearDown(navigation.dispose);
        _watchRetry(probe, navigation);
        probe.setUsableState();
        final renderingError = StateError('loaded $kind cannot render');
        if (kind == 'geo-model') {
          probe.geoError = renderingError;
        } else {
          probe.layerStates[probe.baseLayers.first] = EsriMapInitialLayerState(
            status: const {LayerViewStatus.error},
            error: renderingError,
          );
        }
        await probe.attach();
        expect(probe.initialMapError, contains('could not display'));
        final map = probe.constructedMap!..camera = 'rendering failure camera';
        await probe.retryStartup();
        expect(probe.initialMapError, contains('Rendering recovery is unavailable'));
        expect(probe.initialMapReady, isFalse);
        expect(probe.isStartupRetryPending, isFalse);
        expect(probe.initialMapTimedOut, isFalse);
        expect(probe.retryLoads, isEmpty, reason: 'retryLoad cannot reload already-loaded objects.');
        expect(probe.loads, isEmpty);
        expect(probe.constructedMap, same(map));
        expect(map.camera, 'rendering failure camera');
        final feedback = probe.initialMapError;
        probe.notifyInitialMapStateChanged();
        await tester.pump(const Duration(seconds: 40));
        expect(probe.initialMapError, feedback);
        expect(probe.initialMapTimedOut, isFalse);
        expect(probe.assignments, 1);
        expect(probe.fetches, 1);

        // Only actual SDK recovery can clear the persistent rendering failure.
        probe.geoError = null;
        probe.setUsableState();
        probe.notifyInitialMapStateChanged();
        expect(probe.initialMapReady, isTrue);
        expect(probe.initialMapError, isNull);
      }
    });
  });

  group('Esri startup visibility and timeout', () {
    testWidgets('observer reads current lifecycle immediately and waits only when resumed', (tester) async {
      for (final state in <AppLifecycleState?>[
        AppLifecycleState.resumed,
        null,
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.detached,
      ]) {
        final binding = _LifecycleBinding(state);
        final navigation = _TrackedNavigation()..currentIndex = NavigatorConstants.MAP_TAB;
        addTearDown(navigation.dispose);
        final probe = _VisibilityProbe(binding);
        _watchVisibility(probe, navigation);
        await probe.attach();
        expect(binding.registrations, 1);
        expect(binding.lifecycleReads, 1);
        expect(probe.startupWaitPending, state == AppLifecycleState.resumed);
        if (state != AppLifecycleState.resumed) {
          await tester.pump(const Duration(seconds: 40));
          expect(probe.initialMapError, isNull);
          binding.notify(AppLifecycleState.resumed);
          expect(probe.startupWaitPending, isTrue);
        }
        probe.live = false;
        probe.disposeStartupVisibility();
        expect(binding.observers, isEmpty);
      }
    });

    testWidgets('tab hiding and backgrounding cancel the wait and return starts a fresh 20 seconds', (tester) async {
      final binding = _LifecycleBinding(AppLifecycleState.resumed);
      final navigation = _TrackedNavigation();
      addTearDown(navigation.dispose);
      final probe = _VisibilityProbe(binding);
      _watchVisibility(probe, navigation);
      await probe.attach();
      expect(probe.startupWaitPending, isFalse);
      await tester.pump(const Duration(seconds: 40));
      navigation.currentIndex = NavigatorConstants.MAP_TAB;
      expect(probe.startupWaitPending, isTrue);

      for (final background in [null, AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        await tester.pump(const Duration(seconds: 19));
        if (background == null) {
          navigation.currentIndex = NavigatorConstants.HOME_TAB;
        } else {
          binding.notify(background);
        }
        expect(probe.startupWaitPending, isFalse);
        await tester.pump(const Duration(seconds: 40));
        expect(probe.initialMapError, isNull);
        if (background == null) {
          navigation.currentIndex = NavigatorConstants.MAP_TAB;
        } else {
          binding.notify(AppLifecycleState.resumed);
        }
        expect(probe.startupWaitPending, isTrue);
      }
      await tester.pump(const Duration(seconds: 19));
      expect(probe.initialMapError, isNull);
      await tester.pump(const Duration(seconds: 1));
      expect(probe.initialMapError, 'Map is taking longer than expected. Try again.');
      expect(probe.startupWaitPending, isFalse);
    });

    testWidgets('SDK progress and repeated synchronization preserve the original deadline', (tester) async {
      final binding = _LifecycleBinding(AppLifecycleState.resumed);
      final navigation = _TrackedNavigation()..currentIndex = NavigatorConstants.MAP_TAB;
      addTearDown(navigation.dispose);
      final probe = _VisibilityProbe(binding);
      _watchVisibility(probe, navigation);
      await probe.attach();
      for (var second = 0; second < 19; second++) {
        await tester.pump(const Duration(seconds: 1));
        probe.notifyInitialMapStateChanged();
        probe.notifyStartupWaitStateChanged();
        navigation.currentIndex = NavigatorConstants.MAP_TAB;
        binding.notify(AppLifecycleState.resumed);
      }
      expect(probe.initialMapError, isNull);
      await tester.pump(const Duration(seconds: 1));
      expect(probe.initialMapTimedOut, isTrue);
      expect(probe.initialMapError, 'Map is taking longer than expected. Try again.');
      expect(probe.pendingInitialMapLoadCount, 4);
      expect(probe.loads, hasLength(4));
      final changes = probe.startupChanges;
      await tester.pump(const Duration(seconds: 40));
      probe.notifyStartupWaitStateChanged();
      expect(probe.startupChanges, changes);
      expect(probe.startupWaitPending, isFalse);
    });

    testWidgets('dependency updates retain one listener and replacing the provider detaches the old one', (
      tester,
    ) async {
      final binding = _LifecycleBinding(AppLifecycleState.resumed);
      final first = _TrackedNavigation()..currentIndex = NavigatorConstants.MAP_TAB;
      final replacement = _TrackedNavigation()..currentIndex = NavigatorConstants.MAP_TAB;
      addTearDown(first.dispose);
      addTearDown(replacement.dispose);
      final probe = _VisibilityProbe(binding);
      _watchVisibility(probe, first);
      await probe.attach();
      for (var update = 0; update < 3; update++) {
        probe.initializeStartupVisibility();
        probe.observeStartupNavigation(first);
      }
      expect(first.additions, 1);
      expect(first.removals, 0);
      expect(binding.registrations, 1);
      await tester.pump(const Duration(seconds: 12));
      probe.observeStartupNavigation(replacement);
      expect(first.removals, 1);
      expect(replacement.additions, 1);
      first.currentIndex = NavigatorConstants.HOME_TAB;
      expect(probe.startupWaitPending, isTrue);
      await tester.pump(const Duration(seconds: 8));
      expect(probe.initialMapTimedOut, isTrue);
      probe.live = false;
      probe.disposeStartupVisibility();
      probe.disposeStartupVisibility();
      expect(replacement.removals, 1);
      expect(binding.removals, 1);
    });

    testWidgets('timeout can recover on SDK success while failures, retry, and disposal synchronize the wait', (
      tester,
    ) async {
      final binding = _LifecycleBinding(AppLifecycleState.resumed);
      final navigation = _TrackedNavigation()..currentIndex = NavigatorConstants.MAP_TAB;
      addTearDown(navigation.dispose);
      final probe = _VisibilityProbe(binding);
      _watchVisibility(probe, navigation);
      await probe.attach();
      final map = probe.constructedMap!;
      map.camera = 'user camera';
      await tester.pump(const Duration(seconds: 20));
      expect(probe.initialMapTimedOut, isTrue);
      probe.setUsableState();
      probe.notifyInitialMapStateChanged();
      expect(probe.initialMapReady, isTrue);
      expect(probe.initialMapTimedOut, isFalse);
      expect(probe.initialMapError, isNull);
      expect(probe.canPerformMapActions, isTrue);
      expect(probe.constructedMap, same(map));
      expect(map.camera, 'user camera');
      expect(probe.assignments, 1);
      await tester.pump(const Duration(seconds: 40));
      expect(probe.startupWaitPending, isFalse);
      probe.disposeStartupVisibility();

      final failedBinding = _LifecycleBinding(AppLifecycleState.resumed);
      final failed = _VisibilityProbe(failedBinding);
      _watchVisibility(failed, navigation);
      await failed.attach();
      failed.reportInitialMapFailure(StateError('required resource failed'));
      expect(failed.startupWaitPending, isFalse);
      expect(failed.initialMapTimedOut, isFalse);
      await tester.pump(const Duration(seconds: 40));
      expect(failed.initialMapError, 'Map could not load. Please try again.');
      await failed.initializeMap(); // Existing Reload clears feedback before Step 11's SDK retry work.
      expect(failed.initialMapError, isNull);
      expect(failed.startupWaitPending, isTrue);
      expect(failed.assignments, 1);
      await tester.pump(const Duration(seconds: 20));
      expect(failed.initialMapTimedOut, isTrue);
      failed.reportInitialMapFailure(StateError('required layer cannot draw'), rendering: true);
      expect(failed.initialMapTimedOut, isFalse);
      expect(failed.initialMapError, 'Map could not display. Please try again.');
      await failed.initializeMap();
      expect(failed.startupWaitPending, isTrue);
      failed.live = false;
      failed.disposeStartupVisibility();
      final changes = failed.startupChanges;
      final reads = failed.nativeReads;
      navigation.currentIndex = NavigatorConstants.HOME_TAB;
      failedBinding.notify(AppLifecycleState.resumed);
      failed.mapResource.succeed();
      await tester.pump(const Duration(seconds: 40));
      failed.notifyInitialMapStateChanged();
      expect(failed.startupWaitPending, isFalse);
      expect(failed.startupChanges, changes);
      expect(failed.nativeReads, reads);
      expect(failedBinding.observers, isEmpty);
      expect(navigation.hasTrackedListeners, isFalse);
    });
  });

  group('Esri map construction', () {
    test('configuration finishing while suspended creates no map and resume can initialize it', () async {
      final config = Completer<EsriMapConfig>();
      final probe = _InitializationProbe(() => config.future);
      final pending = probe.initializeMap();
      probe.active = false;
      probe.notifyMapViewReady();
      config.complete(_config);
      await pending;
      expect(probe.candidates, isEmpty);
      expect(probe.mapAttached, isFalse);
      expect(probe.errors, isEmpty);
      probe.active = true;
      await probe.initializeMap();
      expect(probe.candidates, hasLength(1));
      expect(probe.mapAttached, isTrue);
    });

    test('pending startup requests share one configuration future before any view is ready', () async {
      final config = Completer<EsriMapConfig>();
      final probe = _InitializationProbe(() => config.future);

      final first = probe.initializeMap();
      final second = probe.initializeMap();
      expect(second, same(first));
      expect(probe.fetches, 1);
      expect(probe.mapCreated, isFalse);
      expect(probe.viewReady, isFalse);
      expect(probe.mapAttached, isFalse);
      expect(probe.candidates, isEmpty);

      config.complete(_config);
      await first;
      expect(probe.candidates, hasLength(1));
      expect(probe.mapCreated, isTrue);
      expect(probe.viewReady, isFalse);
      expect(probe.mapAttached, isFalse);
    });

    test('failed configuration settles without an unhandled readiness error and permits a fresh attempt', () async {
      final firstConfig = Completer<EsriMapConfig>();
      final retryConfig = Completer<EsriMapConfig>();
      var calls = 0;
      final probe = _InitializationProbe(() => ++calls == 1 ? firstConfig.future : retryConfig.future);

      final failedAttempt = probe.initializeMap();
      firstConfig.completeError(StateError('configuration unavailable'));
      await failedAttempt;
      expect(probe.errors, hasLength(1));
      expect(probe.mapCreated, isFalse);
      expect(probe.constructedMap, isNull);

      final retry = probe.initializeMap();
      expect(retry, isNot(same(failedAttempt)));
      expect(probe.fetches, 2);
      retryConfig.complete(_config);
      await retry;
      expect(probe.mapCreated, isTrue);
      expect(probe.successes, 1);
      expect(probe.candidates, hasLength(1));
    });

    test('a synchronous configuration exception cannot leave a settled attempt cached', () async {
      var calls = 0;
      final probe = _InitializationProbe(() {
        if (++calls == 1) throw StateError('configuration threw synchronously');
        return Future.value(_config);
      });

      final failedAttempt = probe.initializeMap();
      await failedAttempt;
      expect(probe.errors, hasLength(1));
      final retry = probe.initializeMap();
      expect(retry, isNot(same(failedAttempt)));
      await retry;

      expect(probe.fetches, 2);
      expect(probe.mapCreated, isTrue);
      expect(probe.successes, 1);
    });

    test('startup requested after success retains the original map, basemap, and user camera', () async {
      final probe = _InitializationProbe(() => Future.value(_config));
      await probe.initializeMap();
      final originalMap = probe.constructedMap!;
      final originalBasemap = originalMap.basemap;
      originalMap.camera = 'user panned and zoomed';

      await probe.initializeMap();
      await probe.initializeMap();

      expect(probe.constructedMap, same(originalMap));
      expect(probe.constructedMap!.basemap, same(originalBasemap));
      expect(probe.constructedMap!.camera, 'user panned and zoomed');
      expect(probe.candidates, hasLength(1));
      expect(probe.configurations, 1);
      expect(probe.errors, isEmpty);
    });

    test('only a fully configured default map is published and a construction failure can be retried', () async {
      final probe = _InitializationProbe(() => Future.value(_config));
      probe.configure = (map) {
        expect(probe.constructedMap, isNull, reason: 'Do not publish a partially configured map.');
        expect(probe.mapCreated, isFalse);
        if (probe.configurations == 1) throw StateError('initial viewpoint setup failed');
      };

      await probe.initializeMap();
      expect(probe.requestedBasemaps, [BasemapType.defaultMap]);
      expect(probe.errors, hasLength(1));
      expect(probe.constructedMap, isNull);
      expect(probe.mapCreated, isFalse);
      expect(probe.cachedBasemaps, isEmpty);

      await probe.initializeMap();
      expect(probe.requestedBasemaps, [BasemapType.defaultMap, BasemapType.defaultMap]);
      expect(probe.candidates, hasLength(2));
      expect(probe.constructedMap, same(probe.candidates.last));
      expect(probe.cachedBasemaps.keys, [BasemapType.defaultMap]);
      expect(probe.cachedBasemaps[BasemapType.defaultMap], same(probe.constructedMap!.basemap));
      expect(probe.mapCreated, isTrue);
      expect(probe.successes, 1);
    });
  });

  group('Esri map attachment', () {
    test('map-first attachment is synchronous with listeners and attached flag before assignment', () async {
      final probe = _AttachmentProbe(() => Future.value(_config));
      addTearDown(probe.closeStreams);
      await probe.initializeMap();
      expect(probe.mapAttached, isFalse);
      expect(probe.log, isEmpty);

      probe.notifyMapViewReady();

      expect(probe.mapAttached, isTrue);
      expect(probe.log, ['authentication', 'listeners', 'view configuration', 'assignment', 'location start']);
      expect(probe.attachedAtAssignment, [true]);
      expect(probe.receivedEvents, 1, reason: 'Listeners must see events emitted by assigning the map.');
      expect(probe.assignments, 1);
      expect(probe.locationStarts, 1);
      expect(probe.assignedMaps.single, same(probe.constructedMap));
    });

    test('view-first construction attaches before the configuration attempt settles', () async {
      final config = Completer<EsriMapConfig>();
      final probe = _AttachmentProbe(() => config.future);
      addTearDown(probe.closeStreams);
      final pending = probe.initializeMap();

      probe.notifyMapViewReady();
      expect(probe.viewReady, isTrue);
      expect(probe.assignments, 0);
      config.complete(_config);
      await pending;

      expect(probe.attachedAtInitializationSuccess, [true]);
      expect(probe.mapAttached, isTrue);
      expect(probe.assignments, 1);
      expect(probe.receivedEvents, 1);
      expect(probe.locationStarts, 1);
    });

    test('repeated and reentrant view/configuration callbacks keep one attachment and listener set', () async {
      final probe = _AttachmentProbe(() => Future.value(_config));
      addTearDown(probe.closeStreams);
      await probe.initializeMap();
      final original = probe.constructedMap!;
      original.camera = 'retained camera';
      var setupReentered = false;
      probe.duringSetup = () {
        if (setupReentered) return;
        setupReentered = true;
        probe.notifyMapViewReady();
      };
      var assignmentReentered = false;
      probe.duringAssignment = () {
        if (assignmentReentered) return;
        assignmentReentered = true;
        probe.notifyMapViewReady();
      };

      probe.notifyMapViewReady();
      probe.notifyMapViewReady();
      await probe.initializeMap();
      probe.notifyMapViewReady();
      await Future<void>.value();

      expect(probe.assignments, 1);
      expect(probe.locationStarts, 1);
      expect(probe.receivedEvents, 1);
      expect(probe.cancellations, 0);
      expect(probe.log.where((entry) => entry == 'listeners'), hasLength(1));
      expect(probe.constructedMap, same(original));
      expect(original.camera, 'retained camera');
      expect(probe.errors, isEmpty);
    });

    test('setup failure cancels partial listeners, clears attachment, and permits retained-map retry', () async {
      for (final failure in ['authentication', 'listeners', 'view configuration']) {
        final probe = _AttachmentProbe(() => Future.value(_config));
        addTearDown(probe.closeStreams);
        await probe.initializeMap();
        final original = probe.constructedMap;
        probe.failAt = failure;

        probe.notifyMapViewReady();

        expect(probe.errors, hasLength(1), reason: failure);
        expect(probe.mapAttached, isFalse);
        expect(probe.assignments, 0);
        expect(probe.locationStarts, 0);
        expect(probe.events.hasListener, isFalse);
        expect(probe.locations.hasListener, isFalse);
        expect(probe.cancellations, failure == 'authentication' ? 0 : (failure == 'listeners' ? 1 : 2));

        probe.failAt = null;
        await probe.initializeMap(); // The existing Reload path must also retry a retained map's attachment.
        expect(probe.mapAttached, isTrue);
        expect(probe.assignments, 1);
        expect(probe.receivedEvents, 1);
        expect(probe.constructedMap, same(original));
        expect(probe.candidates, hasLength(1));
      }
    });

    test('assignment failure rolls back listeners and retries once; an inactive screen never attaches', () async {
      final probe = _AttachmentProbe(() => Future.value(_config));
      addTearDown(probe.closeStreams);
      await probe.initializeMap();
      final original = probe.constructedMap!;
      original.camera = 'retained camera after failure';
      probe.failAt = 'assignment';

      probe.notifyMapViewReady();
      expect(probe.errors, hasLength(1));
      expect(probe.mapAttached, isFalse);
      expect(probe.cancellations, 2);
      expect(probe.locationStarts, 0);
      expect(probe.attachedAtAssignment, [true]);

      probe.failAt = null;
      probe.notifyMapViewReady();
      probe.notifyMapViewReady();
      expect(probe.assignments, 2);
      expect(probe.assignedMaps, [original]);
      expect(probe.locationStarts, 1);
      expect(probe.receivedEvents, 2, reason: 'Retry must not retain listeners from the failed assignment.');
      expect(probe.constructedMap, same(original));
      expect(original.camera, 'retained camera after failure');

      final removed = _AttachmentProbe(() => Future.value(_config));
      addTearDown(removed.closeStreams);
      await removed.initializeMap();
      removed.live = false;
      removed.notifyMapViewReady();
      expect(removed.viewReady, isFalse);
      expect(removed.mapAttached, isFalse);
      expect(removed.log, isEmpty);
    });
  });

  group('Esri native action guards', () {
    test('direct native actions require attachment and ready startup, including cached callbacks', () async {
      final probe = _ActionProbe(() => Future.value(_config));
      addTearDown(probe.closeStreams);
      final calls = <String>[];
      final callbacks = [
        for (final name in ['map tap', 'pointer', 'camera', 'search selection', 'basemap', 'layer'])
          () => probe.performMapAction(() {
            calls.add(name);
            return name;
          }),
      ];

      probe.loading = false;
      for (final callback in callbacks) {
        expect(callback(), isNull);
      }
      expect(calls, isEmpty);
      await probe.initializeMap();
      for (final callback in callbacks) {
        expect(callback(), isNull, reason: 'Constructing a map is not attachment.');
      }
      probe.notifyMapViewReady();
      probe.loading = true;
      for (final callback in callbacks) {
        expect(callback(), isNull);
      }
      probe.loading = false;
      probe.startupError = true;
      for (final callback in callbacks) {
        expect(callback(), isNull);
      }
      expect(calls, isEmpty);

      probe.startupError = false;
      for (final callback in callbacks) {
        expect(callback(), isNotNull);
      }
      expect(calls, ['map tap', 'pointer', 'camera', 'search selection', 'basemap', 'layer']);
      probe.live = false;
      expect(callbacks.first(), isNull);
      expect(calls, hasLength(6));
    });

    test('controller-dependent reads skip native access before attachment and after removal', () async {
      final probe = _ActionProbe(() => Future.value(_config));
      addTearDown(probe.closeStreams);
      var reads = 0;
      String? read() => probe.readMapController(() {
        reads++;
        return probe.constructedMap!.camera;
      });

      expect(read(), isNull);
      expect(reads, 0);
      await probe.initializeMap();
      expect(read(), isNull);
      expect(reads, 0);
      probe.notifyMapViewReady();
      expect(read(), 'initial campus viewpoint', reason: 'Attached startup observation may read the controller.');
      expect(reads, 1);
      probe.startupError = true;
      expect(read(), 'initial campus viewpoint');
      probe.live = false;
      expect(read(), isNull);
      expect(reads, 2);
    });

    test('delayed camera and layer callbacks recheck feedback and liveness when their results arrive', () async {
      final probe = _ActionProbe(() => Future.value(_config));
      addTearDown(probe.closeStreams);
      await probe.initializeMap();
      probe.notifyMapViewReady();
      probe.loading = false;
      final nativeEffects = <String>[];

      for (final blockedBy in ['loading', 'error', 'removal']) {
        final result = Completer<String>();
        final pending = result.future.then((value) => probe.performMapAction(() => nativeEffects.add(value)));
        probe.loading = blockedBy == 'loading';
        probe.startupError = blockedBy == 'error';
        probe.live = blockedBy != 'removal';
        result.complete('late $blockedBy result');
        await pending;
        expect(nativeEffects, isEmpty);
        probe.loading = false;
        probe.startupError = false;
        probe.live = true;
      }

      await Future.value('ready camera result').then((value) => probe.performMapAction(() => nativeEffects.add(value)));
      expect(nativeEffects, ['ready camera result']);
    });
  });

  group('Esri initial readiness', () {
    test(
      'required loads start after attachment, reuse pending attempts, and discover newly loaded base layers',
      () async {
        final probe = _ReadinessProbe();
        addTearDown(probe.closeStreams);
        probe.observeInitialMap();
        expect(probe.loads, isEmpty);
        await probe.attach();
        expect(probe.loads, probe.requiredInitialMapResources);
        expect(probe.loads, isNot(contains(probe.optionalResource)));
        expect(probe.pendingInitialMapLoadCount, 4);
        probe.observeInitialMap();
        probe.notifyInitialMapStateChanged();
        expect(probe.loads, hasLength(4));

        final discovered = _FakeStartupResource('discovered base layer');
        probe.baseLayers.add(discovered);
        probe.mapResource.succeed();
        probe.basemapResource.succeed();
        await _flushStartupCompletions();
        expect(probe.loads.where((resource) => identical(resource, discovered)), hasLength(1));
        expect(probe.pendingInitialMapLoadCount, 3);
        for (final layer in probe.baseLayers) {
          layer.succeed();
        }
        probe.setUsableState();
        await _flushStartupCompletions();
        expect(probe.initialMapReady, isTrue);
        expect(probe.pendingInitialMapLoadCount, 0);
      },
    );

    test(
      'readiness requires every loaded resource, completed drawing, and a non-null active state for each base layer',
      () async {
        final probe = _ReadinessProbe();
        addTearDown(probe.closeStreams);
        probe.setUsableState();
        probe.drawing = DrawStatus.inProgress;
        await probe.attach();
        expect(probe.initialMapReady, isFalse);
        for (final resource in probe.requiredInitialMapResources) {
          resource.status = LoadStatus.loading;
          probe.drawing = DrawStatus.completed;
          probe.notifyInitialMapStateChanged();
          expect(probe.initialMapReady, isFalse, reason: resource.name);
          resource.status = LoadStatus.loaded;
        }
        for (final layer in probe.baseLayers) {
          for (final state in <EsriMapInitialLayerState?>[
            null,
            const EsriMapInitialLayerState(status: {LayerViewStatus.loading}),
            const EsriMapInitialLayerState(status: {LayerViewStatus.warning}),
            const EsriMapInitialLayerState(status: {LayerViewStatus.outOfScale}),
          ]) {
            probe.layerStates[layer] = state;
            probe.notifyInitialMapStateChanged();
            expect(probe.initialMapReady, isFalse);
          }
          probe.layerStates[layer] = const EsriMapInitialLayerState(status: {LayerViewStatus.active});
        }
        probe.notifyInitialMapStateChanged();
        expect(probe.initialMapReady, isTrue);
        expect(probe.canPerformMapActions, isTrue);
        expect(probe.initialMapError, isNull);
      },
    );

    test('active plus warning is usable with an associated error and optional failures do not block startup', () async {
      final probe = _ReadinessProbe();
      addTearDown(probe.closeStreams);
      probe.setUsableState();
      final warningLayer = probe.baseLayers.first;
      probe.layerStates[warningLayer] = EsriMapInitialLayerState(
        status: const {LayerViewStatus.active, LayerViewStatus.warning},
        error: StateError('partial tiles'),
      );
      probe.optionalResource.status = LoadStatus.failedToLoad;
      probe.optionalResource.error = StateError('optional resource unavailable');
      await probe.attach();
      expect(probe.initialMapReady, isTrue);
      expect(probe.initialMapError, isNull);
      expect(probe.failures, isEmpty);
      expect(probe.warnings, [warningLayer]);
      expect(probe.loads, isEmpty);
    });

    test(
      'metadata and rendering failures are reported immediately while unrelated required loads remain pending',
      () async {
        for (final kind in ['map', 'basemap', 'layer', 'synchronous', 'layer error', 'unwarned error', 'geo-model']) {
          final probe = _ReadinessProbe();
          addTearDown(probe.closeStreams);
          final failure = StateError(kind);
          if (kind == 'synchronous') probe.mapResource.synchronousFailure = failure;
          await probe.attach();
          switch (kind) {
            case 'map':
              probe.mapResource.fail(failure);
            case 'basemap':
              probe.basemapResource.fail(failure);
            case 'layer':
              probe.baseLayers.last.fail(failure);
            case 'layer error':
              probe.layerStates[probe.baseLayers.first] = EsriMapInitialLayerState(
                status: const {LayerViewStatus.active, LayerViewStatus.warning, LayerViewStatus.error},
                error: failure,
              );
            case 'unwarned error':
              probe.layerStates[probe.baseLayers.first] = EsriMapInitialLayerState(
                status: const {LayerViewStatus.active},
                error: failure,
              );
            case 'geo-model':
              probe.geoError = failure;
          }
          probe.notifyInitialMapStateChanged();
          await _flushStartupCompletions();
          expect(probe.initialMapError, isNotNull, reason: kind);
          expect(probe.failures, contains(same(failure)));
          expect(probe.initialMapReady, isFalse);
          expect(probe.canPerformMapActions, isFalse);
          expect(probe.pendingInitialMapLoadCount, greaterThan(0));
          probe.geoError ??= StateError('combined rendering failure');
          probe.notifyInitialMapStateChanged();
          final changes = probe.startupChanges;
          probe.notifyInitialMapStateChanged();
          expect(probe.startupChanges, changes, reason: 'Repeated failure events must keep feedback stable.');
          probe.live = false;
          for (final resource in probe.loads) {
            if (!resource.pending.isCompleted) resource.pending.complete();
          }
          await _flushStartupCompletions();
          expect(probe.pendingInitialMapLoadCount, 0);
        }
      },
    );

    test(
      'current SDK completion can precede load futures and readiness ignores late failures and removed-screen events',
      () async {
        final probe = _ReadinessProbe();
        addTearDown(probe.closeStreams);
        await probe.attach();
        probe.setUsableState();
        probe.notifyInitialMapStateChanged();
        expect(probe.initialMapReady, isTrue);
        expect(probe.pendingInitialMapLoadCount, 4);
        final changes = probe.startupChanges;
        final reads = probe.nativeReads;
        probe.drawing = DrawStatus.inProgress;
        probe.geoError = StateError('late rendering failure');
        for (final resource in probe.loads) {
          resource.fail(StateError('late load failure'));
        }
        probe.notifyInitialMapStateChanged();
        probe.observeInitialMap();
        await _flushStartupCompletions();
        expect(probe.initialMapReady, isTrue);
        expect(probe.initialMapError, isNull);
        expect(probe.failures, isEmpty);
        expect(probe.startupChanges, changes);
        expect(probe.nativeReads, reads);
        expect(probe.pendingInitialMapLoadCount, 0);

        final removed = _ReadinessProbe();
        addTearDown(removed.closeStreams);
        await removed.attach();
        removed.live = false;
        final removedChanges = removed.startupChanges;
        final removedReads = removed.nativeReads;
        removed.baseLayers.add(_FakeStartupResource('must never load after removal'));
        removed.notifyInitialMapStateChanged();
        removed.observeInitialMap();
        for (final resource in removed.loads) {
          resource.succeed();
        }
        await _flushStartupCompletions();
        expect(removed.initialMapReady, isFalse);
        expect(removed.loads, hasLength(4));
        expect(removed.startupChanges, removedChanges);
        expect(removed.nativeReads, removedReads);

        final failedAssignment = _ReadinessProbe();
        addTearDown(failedAssignment.closeStreams);
        failedAssignment.setUsableState();
        failedAssignment.duringAssignment = failedAssignment.notifyInitialMapStateChanged;
        failedAssignment.failAt = 'assignment';
        await failedAssignment.attach();
        expect(failedAssignment.initialMapReady, isFalse, reason: 'An event cannot commit a failed attachment.');
        expect(failedAssignment.initialMapError, isNotNull);
        expect(failedAssignment.loads, isEmpty);
        failedAssignment.failAt = null;
        failedAssignment.notifyMapViewReady();
        expect(failedAssignment.initialMapReady, isTrue);
        expect(failedAssignment.initialMapError, isNull);
      },
    );
  });
}
