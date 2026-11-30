import 'dart:async';

import 'package:arcgis_maps/arcgis_maps.dart' show DrawStatus, LayerViewStatus, LoadStatus;
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_basemaps.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_config.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esrimap.dart'
    show EsriMapInitialization, EsriMapInitialReadiness, EsriMapInitialLayerState;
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
  final requestedBasemaps = <BasemapType>[];
  final candidates = <_FakeMap>[];
  final errors = <Object>[];
  void Function(_FakeMap)? configure;

  @override
  bool get isMapInitializationLive => true;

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

void main() {
  group('Esri map construction', () {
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
