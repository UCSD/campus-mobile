import 'dart:convert';

import 'package:campus_mobile_experimental/core/models/speed_test.dart';
import 'package:campus_mobile_experimental/core/services/speed_test.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wifi_connection/WifiInfo.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('loads signed URLs and Wi-Fi metadata', () async {
    var tokenRequests = 0;
    final requestedUrls = <String>[];
    final service = SpeedTestService(
      connectivityCheck: () async => [ConnectivityResult.wifi],
      wifiInfoReader: () async => _wifiInfo(),
      tokenFetcher: (headers) async {
        tokenRequests++;
        headers['Authorization'] = 'Bearer token';
        return true;
      },
      jsonFetcher: (url, headers) async {
        requestedUrls.add(url);
        return jsonEncode({
          'signed_url': url.endsWith('/download-url')
              ? 'https://example.invalid/download'
              : 'https://example.invalid/upload',
        });
      },
      downloadEndpoint: 'https://example.invalid/download-url',
      uploadEndpoint: 'https://example.invalid/upload-url',
    );

    expect(await service.fetchSignedUrls(), isTrue);

    final model = service.speedTestModel!;
    expect(service.isLoading, isFalse);
    expect(service.error, isNull);
    expect(tokenRequests, 1);
    expect(requestedUrls, ['https://example.invalid/download-url', 'https://example.invalid/upload-url']);
    expect(model.isUCSDWifi, isTrue);
    expect(model.canRunSpeedTest, isTrue);
    expect(model.downloadUrl, 'https://example.invalid/download');
    expect(model.uploadUrl, 'https://example.invalid/upload');
    expect(model.ssid, 'UCSD-PROTECTED');
    expect(model.bssid, 'aa:bb:cc:dd:ee:ff');
    expect(model.ipAddress, '10.0.0.10');
    expect(model.macAddress, '11:22:33:44:55:66');
    expect(model.linkSpeed, '433');
    expect(model.signalStrength, '-55');
    expect(model.frequency, '5180');
    expect(model.channel, '36');
    expect(model.networkID, '42');
    expect(model.isHiddenSSID, 'false');
    expect(model.routerIP, '10.0.0.1');
  });

  test('returns unavailable model without requesting configuration off Wi-Fi', () async {
    var tokenRequests = 0;
    var jsonRequests = 0;
    final service = SpeedTestService(
      connectivityCheck: () async => [ConnectivityResult.none],
      wifiInfoReader: () async => _wifiInfo(),
      tokenFetcher: (headers) async {
        tokenRequests++;
        return true;
      },
      jsonFetcher: (url, headers) async {
        jsonRequests++;
        return jsonEncode({'signed_url': 'https://example.invalid'});
      },
      downloadEndpoint: 'https://example.invalid/download-url',
      uploadEndpoint: 'https://example.invalid/upload-url',
    );

    expect(await service.fetchSignedUrls(), isTrue);

    expect(service.isLoading, isFalse);
    expect(service.error, isNull);
    expect(service.speedTestModel!.isUCSDWifi, isFalse);
    expect(service.speedTestModel!.canRunSpeedTest, isFalse);
    expect(tokenRequests, 0);
    expect(jsonRequests, 0);
  });

  test('fails when the configuration token request fails', () async {
    var jsonRequests = 0;
    final service = SpeedTestService(
      connectivityCheck: () async => [ConnectivityResult.wifi],
      wifiInfoReader: () async => _wifiInfo(),
      tokenFetcher: (headers) async => false,
      jsonFetcher: (url, headers) async {
        jsonRequests++;
        return jsonEncode({'signed_url': 'https://example.invalid'});
      },
      downloadEndpoint: 'https://example.invalid/download-url',
      uploadEndpoint: 'https://example.invalid/upload-url',
    );

    expect(await service.fetchSignedUrls(), isFalse);

    expect(service.isLoading, isFalse);
    expect(service.error, contains('authenticate'));
    expect(service.speedTestModel!.isUCSDWifi, isFalse);
    expect(service.speedTestModel!.canRunSpeedTest, isFalse);
    expect(jsonRequests, 0);
  });

  test('fails when signed URL responses are malformed or incomplete', () async {
    for (final downloadResponse in <dynamic>[
      'not-json',
      null,
      jsonEncode({'missing': 'signed_url'}),
      jsonEncode({'signed_url': '   '}),
    ]) {
      final service = SpeedTestService(
        connectivityCheck: () async => [ConnectivityResult.wifi],
        wifiInfoReader: () async => _wifiInfo(),
        tokenFetcher: (headers) async => true,
        jsonFetcher: (url, headers) async => downloadResponse,
        downloadEndpoint: 'https://example.invalid/download-url',
        uploadEndpoint: 'https://example.invalid/upload-url',
      );

      expect(await service.fetchSignedUrls(), isFalse);
      expect(service.error, isNotNull);
      expect(service.isLoading, isFalse);
      expect(service.speedTestModel!.canRunSpeedTest, isFalse);
    }
  });

  test('connectivity errors become service errors', () async {
    final service = SpeedTestService(
      connectivityCheck: () async => throw Exception('permission denied'),
      wifiInfoReader: () async => _wifiInfo(),
      tokenFetcher: (headers) async => true,
      jsonFetcher: (url, headers) async => jsonEncode({'signed_url': 'https://example.invalid'}),
      downloadEndpoint: 'https://example.invalid/download-url',
      uploadEndpoint: 'https://example.invalid/upload-url',
    );

    expect(await service.fetchSignedUrls(), isFalse);
    expect(service.error, contains('permission denied'));
    expect(service.isLoading, isFalse);
  });

  test('simulation check honors the injected device result', () async {
    var result = true;
    final service = SpeedTestService(simulatorCheck: () async => result);

    expect(await service.checkSimulation(), isTrue);
    result = false;
    expect(await service.checkSimulation(), isFalse);
  });

  test('fetchNetworkDiagnostics returns null off Wi-Fi and info on Wi-Fi', () async {
    var connectivity = [ConnectivityResult.none];
    final service = SpeedTestService(
      connectivityCheck: () async => connectivity,
      wifiInfoReader: () async => _wifiInfo(),
    );

    expect(await service.fetchNetworkDiagnostics(), isNull);
    connectivity = [ConnectivityResult.wifi];
    expect((await service.fetchNetworkDiagnostics())!.ssid, 'UCSD-PROTECTED');
  });

  test('model requires valid signed URLs and Wi-Fi availability', () {
    final wifi = _wifiInfo();
    final model = SpeedTestModel.fromJson(
      wifi,
      {'signed_url': 'https://example.invalid/download'},
      {'signed_url': 'https://example.invalid/upload'},
      true,
    );

    expect(model.canRunSpeedTest, isTrue);
    expect(SpeedTestModel.fromJson(wifi, null, null, true).canRunSpeedTest, isFalse);
    expect(SpeedTestModel.fromJson(null, null, null, false).canRunSpeedTest, isFalse);
  });
}

WifiInfo _wifiInfo() => WifiInfo.withMap({
  'SSID': 'UCSD-PROTECTED',
  'BSSID': 'aa:bb:cc:dd:ee:ff',
  'IP': '10.0.0.10',
  'MACADDRESS': '11:22:33:44:55:66',
  'LINKSPEED': '433',
  'SIGNALSTRENGTH': '-55',
  'FREQUENCY': '5180',
  'CHANNEL': '36',
  'NETWORKID': '42',
  'ISHIDDENSSID': 'false',
  'ROUTERIP': '10.0.0.1',
});
