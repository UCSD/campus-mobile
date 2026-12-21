import 'dart:async';
import 'dart:convert';

import 'package:campus_mobile_experimental/core/services/esri_map_services/esrimap_config_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _assetPath = EsriMapConfigService.ASSET_FALLBACK_PATH;

String _configJson(String label, {Map<String, dynamic>? controls}) => jsonEncode({
  'portals': <String, String>{},
  'serviceUrls': <String, String>{},
  'basemaps': {
    'defaultMap': {'label': label, 'thumbnailAsset': 'map.png', 'baseLayers': <Object>[]},
  },
  'layers': <String, Object>{},
  'scenes': <String, Object>{},
  'features': {'aiSearch': false, 'scenes': false, if (controls != null) 'mapControls': controls},
  'searchCategories': <Object>[],
});

ByteData _assetBytes(String value) => ByteData.sublistView(Uint8List.fromList(utf8.encode(value)));

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late EsriMapConfigService service;
  late MockClient client;
  late Future<ByteData?> Function() readAsset;
  late Future<http.Response> Function() remoteResponse;
  late Completer<void> remoteStarted;
  late int assetReads;
  late int remoteRequests;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    rootBundle.evict(_assetPath);
    service = EsriMapConfigService.forTesting();
    assetReads = 0;
    remoteRequests = 0;
    remoteStarted = Completer<void>();
    readAsset = () async => _assetBytes(_configJson('Local'));
    remoteResponse = () async => http.Response('', 503);
    binding.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', (message) {
      expect(utf8.decode(message!.buffer.asUint8List(message.offsetInBytes, message.lengthInBytes)), _assetPath);
      assetReads++;
      return readAsset();
    });
    client = MockClient((request) {
      expect(request.method, 'GET');
      expect(request.url.toString(), '${EsriMapConfigService.BASE_URL}/config');
      remoteRequests++;
      if (!remoteStarted.isCompleted) remoteStarted.complete();
      return remoteResponse();
    });
  });

  tearDown(() {
    rootBundle.evict(_assetPath);
    binding.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', null);
    client.close();
  });

  group('EsriMapConfigService retry', () {
    test(
      'cached disable controls survive offline startup before map creation',
      () => http.runWithClient(() async {
        SharedPreferences.setMockInitialValues({
          'esri_map_runtime_controls': jsonEncode({
            'mapEnabled': false,
            'layers': {'construction': false},
          }),
        });
        await service.loadRuntimeControls();
        expect(service.runtimeControls.mapEnabled, isFalse);
        await service.fetch();
        await service.refreshRemoteControls();
        expect(service.runtimeControls.mapEnabled, isFalse);
        expect(service.runtimeControls.layerEnabled('construction'), isFalse);
        expect(assetReads, 1);
      }, () => client),
    );

    test(
      'remote controls publish, persist, and reject malformed updates without losing the last valid state',
      () => http.runWithClient(() async {
        await service.loadRuntimeControls();
        var changes = 0;
        service.addListener(() => changes++);
        remoteResponse = () async => http.Response(
          _configJson(
            'Disabled remotely',
            controls: {
              'mapEnabled': false,
              'alternateBasemapsEnabled': false,
              'locationTrackingEnabled': false,
              'layers': {'construction': false},
            },
          ),
          200,
        );
        await service.fetch();
        await service.refreshRemoteControls();
        expect(changes, 1);
        expect(service.runtimeControls.mapEnabled, isFalse);
        expect(service.runtimeControls.alternateBasemapsEnabled, isFalse);
        expect((await service.fetch()).basemaps['defaultMap']!.label, 'Disabled remotely');
        final restarted = EsriMapConfigService.forTesting();
        await restarted.loadRuntimeControls();
        expect(restarted.runtimeControls.mapEnabled, isFalse);
        expect(restarted.runtimeControls.layerEnabled('construction'), isFalse);
        remoteResponse = () async => http.Response(_configJson('Malformed', controls: {'mapEnabled': 'true'}), 200);
        await service.refreshRemoteControls();
        expect(changes, 1);
        expect(service.runtimeControls.mapEnabled, isFalse);
        expect(service.cached!.basemaps['defaultMap']!.label, 'Disabled remotely');
        expect(assetReads, 1);
      }, () => client),
    );

    test(
      'missing asset can be read again after the failed fetch',
      () => http.runWithClient(() async {
        readAsset = () async => null;
        await expectLater(service.fetch(), throwsA(isA<FlutterError>()));
        expect(service.cached, isNull);
        expect(remoteRequests, 0);

        readAsset = () async => _assetBytes(_configJson('Recovered'));
        final recovered = await service.fetch();
        expect(recovered.basemaps['defaultMap']!.label, 'Recovered');
        expect(service.cached, same(recovered));
        expect(assetReads, 2);
        await remoteStarted.future;
        expect(remoteRequests, 1);
      }, () => client),
    );

    test(
      'invalid JSON is evicted so the corrected asset can be parsed',
      () => http.runWithClient(() async {
        readAsset = () async => _assetBytes('{invalid JSON');
        await expectLater(service.fetch(), throwsA(isA<FormatException>()));
        expect(service.cached, isNull);
        expect(remoteRequests, 0);

        readAsset = () async => _assetBytes(_configJson('Corrected JSON'));
        final recovered = await service.fetch();
        expect(recovered.basemaps['defaultMap']!.label, 'Corrected JSON');
        expect(assetReads, 2);
        await remoteStarted.future;
        expect(remoteRequests, 1);
      }, () => client),
    );

    test(
      'invalid configuration data is evicted without poisoning later retries',
      () => http.runWithClient(() async {
        final invalid = jsonDecode(_configJson('Invalid')) as Map<String, dynamic>;
        (invalid['basemaps'] as Map<String, dynamic>)['defaultMap']['label'] = 42;
        readAsset = () async => _assetBytes(jsonEncode(invalid));
        await expectLater(service.fetch(), throwsA(isA<TypeError>()));
        expect(service.cached, isNull);
        expect(remoteRequests, 0);

        // A second failure must also be cleared; recovery is not limited to one retry.
        readAsset = () async => null;
        await expectLater(service.fetch(), throwsA(isA<FlutterError>()));
        readAsset = () async => _assetBytes(_configJson('Valid configuration'));
        final recovered = await service.fetch();
        expect(recovered.basemaps['defaultMap']!.label, 'Valid configuration');
        expect(assetReads, 3);
        await remoteStarted.future;
        expect(remoteRequests, 1);
      }, () => client),
    );

    test(
      'concurrent callers share both the failed attempt and one fresh retry',
      () => http.runWithClient(() async {
        final failedRead = Completer<ByteData?>();
        final firstReadStarted = Completer<void>();
        readAsset = () {
          firstReadStarted.complete();
          return failedRead.future;
        };
        final first = service.fetch();
        final concurrent = service.fetch();
        expect(concurrent, same(first));
        final firstFailure = expectLater(first, throwsA(isA<FlutterError>()));
        final concurrentFailure = expectLater(concurrent, throwsA(isA<FlutterError>()));
        await firstReadStarted.future;
        expect(assetReads, 1);
        failedRead.complete(null);
        await Future.wait([firstFailure, concurrentFailure]);

        final successfulRead = Completer<ByteData?>();
        final retryReadStarted = Completer<void>();
        readAsset = () {
          retryReadStarted.complete();
          return successfulRead.future;
        };
        final retry = service.fetch();
        expect(retry, isNot(same(first)));
        final concurrentRetry = service.fetch();
        expect(concurrentRetry, same(retry));
        await retryReadStarted.future;
        expect(assetReads, 2);
        expect(remoteRequests, 0);
        successfulRead.complete(_assetBytes(_configJson('Shared retry')));
        final results = await Future.wait([retry, concurrentRetry]);
        expect(results[0], same(results[1]));
        expect(results[0].basemaps['defaultMap']!.label, 'Shared retry');
        expect(service.fetch(), same(retry));
        expect(assetReads, 2);
        await remoteStarted.future;
        expect(remoteRequests, 1);
      }, () => client),
    );

    test(
      'recovered local configuration is usable before background refresh completes',
      () => http.runWithClient(() async {
        readAsset = () async => null;
        await expectLater(service.fetch(), throwsA(isA<FlutterError>()));

        final refresh = Completer<http.Response>();
        remoteResponse = () => refresh.future;
        addTearDown(() async {
          if (!refresh.isCompleted) refresh.complete(http.Response('', 503));
          await Future<void>.delayed(Duration.zero);
        });
        readAsset = () async => _assetBytes(_configJson('Local before refresh'));
        final local = await service.fetch();
        expect(local.basemaps['defaultMap']!.label, 'Local before refresh');
        expect(service.cached, same(local));
        expect(refresh.isCompleted, isFalse);
        await remoteStarted.future;
        expect(remoteRequests, 1);

        refresh.complete(http.Response(_configJson('Remote refresh'), 200));
        await Future<void>.delayed(Duration.zero);
        expect(service.cached!.basemaps['defaultMap']!.label, 'Remote refresh');
        expect(local.basemaps['defaultMap']!.label, 'Local before refresh');
        await service.fetch();
        expect(assetReads, 2);
        expect(remoteRequests, 1);
      }, () => client),
    );
  });
}
