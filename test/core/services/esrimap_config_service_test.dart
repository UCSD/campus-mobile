import 'dart:async';
import 'dart:convert';

import 'package:campus_mobile_experimental/core/services/esri_map_services/esrimap_config_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _assetPath = EsriMapConfigService.ASSET_FALLBACK_PATH;

String _configJson(String label) => jsonEncode({
  'portals': <String, String>{},
  'serviceUrls': <String, String>{},
  'basemaps': {
    'defaultMap': {'label': label, 'thumbnailAsset': 'map.png', 'baseLayers': <Object>[]},
  },
  'layers': <String, Object>{},
  'scenes': <String, Object>{},
  'features': {'aiSearch': false, 'scenes': false},
  'searchCategories': <Object>[],
});

ByteData _assetBytes(String value) => ByteData.sublistView(Uint8List.fromList(utf8.encode(value)));

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late EsriMapConfigService service;
  late Future<ByteData?> Function() readAsset;
  late int assetReads;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    rootBundle.evict(_assetPath);
    service = EsriMapConfigService.forTesting();
    assetReads = 0;
    readAsset = () async => _assetBytes(_configJson('Local'));
    binding.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', (message) {
      expect(utf8.decode(message!.buffer.asUint8List(message.offsetInBytes, message.lengthInBytes)), _assetPath);
      assetReads++;
      return readAsset();
    });
  });

  tearDown(() {
    rootBundle.evict(_assetPath);
    binding.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', null);
  });

  group('EsriMapConfigService retry', () {
    test(
      'cached disable controls survive offline startup before map creation',
      () async {
        SharedPreferences.setMockInitialValues({
          'esri_map_runtime_controls': jsonEncode({
            'mapEnabled': false,
            'layers': {'construction': false},
          }),
        });
        await service.loadRuntimeControls();
        expect(service.runtimeControls.mapEnabled, isFalse);
        await service.fetch();
        expect(service.runtimeControls.mapEnabled, isFalse);
        expect(service.runtimeControls.layerEnabled('construction'), isFalse);
        expect(assetReads, 1);
      },
    );

    test(
      'missing asset can be read again after the failed fetch',
      () async {
        readAsset = () async => null;
        await expectLater(service.fetch(), throwsA(isA<FlutterError>()));
        expect(service.cached, isNull);

        readAsset = () async => _assetBytes(_configJson('Recovered'));
        final recovered = await service.fetch();
        expect(recovered.basemaps['defaultMap']!.label, 'Recovered');
        expect(service.cached, same(recovered));
        expect(assetReads, 2);
      },
    );

    test(
      'invalid JSON is evicted so the corrected asset can be parsed',
      () async {
        readAsset = () async => _assetBytes('{invalid JSON');
        await expectLater(service.fetch(), throwsA(isA<FormatException>()));
        expect(service.cached, isNull);

        readAsset = () async => _assetBytes(_configJson('Corrected JSON'));
        final recovered = await service.fetch();
        expect(recovered.basemaps['defaultMap']!.label, 'Corrected JSON');
        expect(assetReads, 2);
      },
    );

    test(
      'invalid configuration data is evicted without poisoning later retries',
      () async {
        final invalid = jsonDecode(_configJson('Invalid')) as Map<String, dynamic>;
        (invalid['basemaps'] as Map<String, dynamic>)['defaultMap']['label'] = 42;
        readAsset = () async => _assetBytes(jsonEncode(invalid));
        await expectLater(service.fetch(), throwsA(isA<TypeError>()));
        expect(service.cached, isNull);

        // A second failure must also be cleared; recovery is not limited to one retry.
        readAsset = () async => null;
        await expectLater(service.fetch(), throwsA(isA<FlutterError>()));
        readAsset = () async => _assetBytes(_configJson('Valid configuration'));
        final recovered = await service.fetch();
        expect(recovered.basemaps['defaultMap']!.label, 'Valid configuration');
        expect(assetReads, 3);
      },
    );

    test(
      'concurrent callers share both the failed attempt and one fresh retry',
      () async {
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
        successfulRead.complete(_assetBytes(_configJson('Shared retry')));
        final results = await Future.wait([retry, concurrentRetry]);
        expect(results[0], same(results[1]));
        expect(results[0].basemaps['defaultMap']!.label, 'Shared retry');
        expect(service.fetch(), same(retry));
        expect(assetReads, 2);
      },
    );
  });
}
