import 'dart:async';

import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_basemaps.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_config.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esrimap.dart' show EsriMapInitialization;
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
}
