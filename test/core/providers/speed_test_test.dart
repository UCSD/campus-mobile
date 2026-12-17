import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:campus_mobile_experimental/core/providers/speed_test.dart';
import 'package:campus_mobile_experimental/core/services/speed_test.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wifi_connection/WifiInfo.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('initialization reaches idle on Wi-Fi and loads signed URLs once', () async {
    await _withSpeedTest((fixture) async {
      await fixture.provider.init();

      expect(fixture.provider.state, isA<SpeedTestIdle>());
      expect(fixture.provider.isLoading, isFalse);
      expect(fixture.provider.isUCSDNetwork, isTrue);
      expect(fixture.provider.onSimulator, isFalse);
      expect(fixture.provider.error, isNull);
      expect(fixture.tokenRequests, 1);
      expect(fixture.configRequests, hasLength(2));
    });
  });

  test('simulator mode clears loading and skips configuration requests', () async {
    await _withSpeedTest((fixture) async {
      fixture.simulator = true;

      await fixture.provider.init();

      expect(fixture.provider.state, isA<SpeedTestSimulated>());
      expect(fixture.provider.isLoading, isFalse);
      expect(fixture.provider.onSimulator, isTrue);
      expect(fixture.provider.error, isNull);
      expect(fixture.tokenRequests, 0);
      expect(fixture.configRequests, isEmpty);
    });
  });

  test('no Wi-Fi shows unavailable without requesting configuration', () async {
    await _withSpeedTest((fixture) async {
      fixture.wifi = false;

      await fixture.provider.init();

      expect(fixture.provider.state, isA<SpeedTestUnavailable>());
      expect(fixture.provider.isLoading, isFalse);
      expect(fixture.provider.isUCSDNetwork, isFalse);
      expect(fixture.provider.error, isNull);
      expect(fixture.tokenRequests, 0);
      expect(fixture.configRequests, isEmpty);
    });
  });

  test('configuration failure surfaces failure and clears loading', () async {
    await _withSpeedTest((fixture) async {
      fixture.tokenSucceeds = false;

      await fixture.provider.init();

      expect(fixture.provider.state, isA<SpeedTestFailure>());
      expect(fixture.provider.error, isNotNull);
      expect(fixture.provider.isLoading, isFalse);
      expect(fixture.tokenRequests, 1);
      expect(fixture.configRequests, isEmpty);
    });
  });

  test('concurrent initialization calls share one in-flight load', () async {
    await _withSpeedTest((fixture) async {
      fixture.configGate = Completer<void>();

      final first = fixture.provider.init();
      final second = fixture.provider.init();

      expect(identical(first, second), isTrue);
      await fixture.configStarted.future.timeout(const Duration(seconds: 5));
      fixture.configGate!.complete();
      await Future.wait([first, second]);

      expect(fixture.provider.state, isA<SpeedTestIdle>());
      expect(fixture.tokenRequests, 1);
      expect(fixture.configRequests, hasLength(2));
    });
  });

  test('successful run transfers data, reports progress, and logs diagnostics once', () async {
    await _withSpeedTest((fixture) async {
      await fixture.provider.startSpeedTest();
      await _flushAsync();

      expect(fixture.provider.state, isA<SpeedTestSuccess>());
      final success = fixture.provider.state as SpeedTestSuccess;
      expect(success.downloadMbps, greaterThan(0));
      expect(success.uploadMbps, greaterThan(0));
      expect(fixture.provider.speedTestDone, isTrue);
      expect(fixture.downloadRequests, 1);
      expect(fixture.uploadRequests, 1);
      expect(fixture.uploadedBytes, greaterThan(0));

      final runningStates = fixture.states.whereType<SpeedTestRunning>().toList();
      expect(runningStates.any((state) => state.phase == SpeedTestPhase.download), isTrue);
      expect(runningStates.any((state) => state.phase == SpeedTestPhase.upload), isTrue);
      expect(
        runningStates.every(
          (state) => state.overallProgress.isFinite && state.overallProgress >= 0 && state.overallProgress <= 1,
        ),
        isTrue,
      );

      expect(fixture.logs, hasLength(1));
      final log = fixture.logs.single;
      expect(log.url, endsWith('?type=WIFI'));
      expect(log.payload['SSID'], 'UCSD-PROTECTED');
      expect(log.payload['DownloadSpeed'], isNotEmpty);
      expect(log.payload['UploadSpeed'], isNotEmpty);
    });
  });

  test('download HTTP failure ends in failure without upload or diagnostics', () async {
    await _withSpeedTest((fixture) async {
      fixture.downloadStatusCode = 500;

      await fixture.provider.startSpeedTest();
      await _flushAsync();

      expect(fixture.provider.state, isA<SpeedTestFailure>());
      expect(fixture.provider.error, isNotNull);
      expect(fixture.provider.isLoading, isFalse);
      expect(fixture.downloadRequests, 1);
      expect(fixture.uploadRequests, 0);
      expect(fixture.logs, isEmpty);
    });
  });

  test('upload HTTP failure ends in failure without diagnostics', () async {
    await _withSpeedTest((fixture) async {
      fixture.uploadStatusCode = 500;

      await fixture.provider.startSpeedTest();
      await _flushAsync();

      expect(fixture.provider.state, isA<SpeedTestFailure>());
      expect(fixture.provider.error, isNotNull);
      expect(fixture.downloadRequests, 1);
      expect(fixture.uploadRequests, 1);
      expect(fixture.logs, isEmpty);
    });
  });

  test('missing download file fails upload phase safely', () async {
    await _withSpeedTest((fixture) async {
      fixture.useEmptyUploadDirectory = true;

      await fixture.provider.startSpeedTest();
      await _flushAsync();

      final state = fixture.provider.state;
      expect(state, isA<SpeedTestFailure>());
      expect((state as SpeedTestFailure).message, contains('download file'));
      expect(fixture.downloadRequests, 1);
      expect(fixture.uploadRequests, 0);
      expect(fixture.logs, isEmpty);
    });
  });

  test('timeout cancels an in-flight download and sends diagnostics once', () async {
    await _withSpeedTest(timeout: const Duration(milliseconds: 120), (fixture) async {
      fixture.downloadGate = Completer<void>();

      await fixture.provider.startSpeedTest();
      await _flushAsync();

      final state = fixture.provider.state;
      expect(state, isA<SpeedTestTimeout>());
      expect((state as SpeedTestTimeout).downloadCompleted, isFalse);
      expect(fixture.provider.isLoading, isFalse);
      expect(fixture.downloadRequests, 1);
      expect(fixture.uploadRequests, 0);
      expect(fixture.logs, hasLength(1));

      expect(fixture.provider.cancelDownload, returnsNormally);
      expect(fixture.provider.cancelUpload, returnsNormally);
    });
  });

  test('timeout during upload keeps the completed download speed', () async {
    await _withSpeedTest(timeout: const Duration(milliseconds: 220), (fixture) async {
      fixture.uploadGate = Completer<void>();

      await fixture.provider.startSpeedTest();
      await _flushAsync();

      final state = fixture.provider.state;
      expect(state, isA<SpeedTestTimeout>());
      final timeout = state as SpeedTestTimeout;
      expect(timeout.downloadCompleted, isTrue);
      expect(timeout.downloadMbps, greaterThan(0));
      expect(fixture.uploadRequests, 1);
      expect(fixture.logs, hasLength(1));
    });
  });

  test('duplicate start calls while running do not start another transfer', () async {
    await _withSpeedTest((fixture) async {
      fixture.downloadGate = Completer<void>();

      final firstRun = fixture.provider.startSpeedTest();
      await fixture.downloadStarted.future.timeout(const Duration(seconds: 5));

      await fixture.provider.startSpeedTest();
      expect(fixture.downloadRequests, 1);

      fixture.downloadGate!.complete();
      await firstRun;
      await _flushAsync();

      expect(fixture.provider.state, isA<SpeedTestSuccess>());
      expect(fixture.downloadRequests, 1);
      expect(fixture.uploadRequests, 1);
    });
  });

  test('reload during a run cancels old work and ignores stale completion', () async {
    await _withSpeedTest((fixture) async {
      fixture.downloadGate = Completer<void>();

      final oldRun = fixture.provider.startSpeedTest();
      await fixture.downloadStarted.future.timeout(const Duration(seconds: 5));

      await fixture.provider.init();
      expect(fixture.provider.state, isA<SpeedTestIdle>());

      fixture.downloadGate!.complete();
      await oldRun;
      await _flushAsync();

      expect(fixture.provider.state, isA<SpeedTestIdle>());
      expect(fixture.uploadRequests, 0);
      expect(fixture.logs, isEmpty);
    });
  });

  test('manual cancellation returns to idle without diagnostics', () async {
    await _withSpeedTest((fixture) async {
      fixture.downloadGate = Completer<void>();

      final run = fixture.provider.startSpeedTest();
      await fixture.downloadStarted.future.timeout(const Duration(seconds: 5));

      fixture.provider.cancelSpeedTest();
      expect(fixture.provider.state, isA<SpeedTestIdle>());

      fixture.downloadGate!.complete();
      await run;
      await _flushAsync();

      expect(fixture.provider.state, isA<SpeedTestIdle>());
      expect(fixture.provider.percentDownloaded, 0);
      expect(fixture.uploadRequests, 0);
      expect(fixture.logs, isEmpty);
    });
  });

  test('disposal during an active transfer does not notify or throw', () async {
    await _withSpeedTest((fixture) async {
      fixture.downloadGate = Completer<void>();

      final run = fixture.provider.startSpeedTest();
      await fixture.downloadStarted.future.timeout(const Duration(seconds: 5));

      fixture.disposeProvider();
      fixture.downloadGate!.complete();

      await expectLater(run, completes);
      await _flushAsync();
      expect(fixture.logs, isEmpty);
    });
  });

  test('report issue only sends after a completed test and includes current speeds', () async {
    await _withSpeedTest((fixture) async {
      expect(await fixture.provider.reportIssue(), isFalse);
      expect(fixture.logs, isEmpty);

      await fixture.provider.startSpeedTest();
      await _flushAsync();
      expect(fixture.logs, hasLength(1));

      expect(await fixture.provider.reportIssue(), isTrue);
      expect(fixture.logs, hasLength(2));
      final report = fixture.logs.last;
      expect(report.url, endsWith('?type=WIFIREPORT'));
      expect(report.payload.keys, containsAll(['userId', 'userLogin', 'DownloadSpeed', 'UploadSpeed']));
      expect(report.payload['DownloadSpeed'], isNotEmpty);
      expect(report.payload['UploadSpeed'], isNotEmpty);
    });
  });

  test('safe helpers work before initialization and with invalid progress', () async {
    await _withSpeedTest((fixture) async {
      expect(fixture.provider.cancelDownload, returnsNormally);
      expect(fixture.provider.cancelUpload, returnsNormally);
      expect(fixture.provider.cancelSpeedTest, returnsNormally);
      expect(await fixture.provider.sendNetworkDiagnostics(), isFalse);
      expect(await fixture.provider.reportIssue(), isFalse);
    });

    const invalidProgress = SpeedTestRunning(
      phase: SpeedTestPhase.download,
      downloadProgress: double.nan,
      uploadProgress: double.infinity,
      currentSpeedMbps: 0,
      secondsElapsed: 0,
    );
    expect(invalidProgress.overallProgress, 0);
  });
}

Future<void> _flushAsync() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Future<void> _withSpeedTest(
  Future<void> Function(_SpeedTestFixture fixture) verify, {
  Duration timeout = const Duration(seconds: 5),
}) => HttpOverrides.runZoned(() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final tempDirectory = await Directory.systemTemp.createTemp('ma752_speed_test_');
  final fixture = _SpeedTestFixture(server.port, tempDirectory, timeout);
  server.listen(fixture.handleRequest);
  try {
    await verify(fixture);
  } finally {
    fixture.releaseGates();
    await _flushAsync();
    if (!fixture.providerDisposed) fixture.provider.dispose();
    await server.close(force: true);
    if (tempDirectory.existsSync()) await tempDirectory.delete(recursive: true);
  }
}, createHttpClient: (context) => _LocalHttpOverrides().createHttpClient(context));

class _LocalHttpOverrides extends HttpOverrides {}

class _LogEntry {
  _LogEntry(this.url, this.payload);

  final String url;
  final Map<String, dynamic> payload;
}

class _SpeedTestFixture {
  _SpeedTestFixture(this.port, this.tempDirectory, this.timeout) {
    emptyDirectory = Directory('${tempDirectory.path}${Platform.pathSeparator}empty')..createSync();
    service = SpeedTestService(
      simulatorCheck: () async => simulator,
      connectivityCheck: () async => wifi ? [ConnectivityResult.wifi] : [ConnectivityResult.none],
      wifiInfoReader: () async => wifi ? _wifiInfo() : null,
      tokenFetcher: (headers) async {
        tokenRequests++;
        if (!tokenSucceeds) return false;
        headers['Authorization'] = 'Bearer config-token';
        return true;
      },
      jsonFetcher: (url, headers) async {
        configRequests.add(url);
        if (!configStarted.isCompleted) configStarted.complete();
        await configGate?.future;
        if (url.endsWith('/download-url')) {
          return jsonEncode({'signed_url': '$baseUrl/download'});
        }
        return jsonEncode({'signed_url': '$baseUrl/upload'});
      },
      downloadEndpoint: '$baseUrl/download-url',
      uploadEndpoint: '$baseUrl/upload-url',
    );
    provider = SpeedTestProvider(
      service: service,
      documentsDirectoryProvider: _documentsDirectory,
      getNewToken: (headers) async {
        headers['Authorization'] = 'Bearer logger-token';
        return loggerTokenSucceeds;
      },
      authorizedPost: (url, headers, body) async {
        if (failLogPost) throw Exception('logger unavailable');
        final decoded = jsonDecode(body as String) as Map;
        logs.add(_LogEntry(url, Map<String, dynamic>.from(decoded)));
        return {'ok': true};
      },
      loggerEndpointProvider: () => loggerEnabled ? '$baseUrl/logger' : null,
      timeout: timeout,
    );
    provider.addListener(() => states.add(provider.state));
  }

  final int port;
  final Directory tempDirectory;
  final Duration timeout;
  late final Directory emptyDirectory;
  late final SpeedTestService service;
  late final SpeedTestProvider provider;

  final states = <SpeedTestState>[];
  final logs = <_LogEntry>[];
  final configRequests = <String>[];
  final configStarted = Completer<void>();
  final downloadStarted = Completer<void>();
  final uploadStarted = Completer<void>();
  final uploadBodyReceived = Completer<void>();

  Completer<void>? configGate;
  Completer<void>? downloadGate;
  Completer<void>? uploadGate;

  bool simulator = false;
  bool wifi = true;
  bool tokenSucceeds = true;
  bool loggerEnabled = true;
  bool loggerTokenSucceeds = true;
  bool failLogPost = false;
  bool useEmptyUploadDirectory = false;
  bool providerDisposed = false;

  int tokenRequests = 0;
  int downloadRequests = 0;
  int uploadRequests = 0;
  int uploadedBytes = 0;
  int directoryCalls = 0;
  int downloadStatusCode = 200;
  int uploadStatusCode = 200;
  int downloadSize = 256 * 1024;
  int downloadChunkSize = 64 * 1024;
  Duration downloadChunkDelay = const Duration(milliseconds: 5);

  String get baseUrl => 'http://127.0.0.1:$port';

  Future<Directory> _documentsDirectory() async {
    final call = directoryCalls++;
    if (useEmptyUploadDirectory && call == 1) return emptyDirectory;
    return tempDirectory;
  }

  void disposeProvider() {
    providerDisposed = true;
    provider.dispose();
  }

  void releaseGates() {
    _complete(configGate);
    _complete(downloadGate);
    _complete(uploadGate);
  }

  void _complete(Completer<void>? gate) {
    if (gate != null && !gate.isCompleted) gate.complete();
  }

  Future<void> handleRequest(HttpRequest request) async {
    try {
      if (request.uri.path == '/download') {
        downloadRequests++;
        _complete(downloadStarted);
        await downloadGate?.future;
        request.response.statusCode = downloadStatusCode;
        if (downloadStatusCode != 200) {
          await request.response.close();
          return;
        }

        request.response.headers.contentLength = downloadSize;
        var remaining = downloadSize;
        while (remaining > 0) {
          final size = remaining > downloadChunkSize ? downloadChunkSize : remaining;
          request.response.add(List<int>.filled(size, 65));
          await request.response.flush();
          remaining -= size;
          if (downloadChunkDelay > Duration.zero) await Future<void>.delayed(downloadChunkDelay);
        }
        await request.response.close();
        return;
      }

      if (request.uri.path == '/upload') {
        uploadRequests++;
        _complete(uploadStarted);
        await for (final chunk in request) {
          uploadedBytes += chunk.length;
        }
        _complete(uploadBodyReceived);
        await uploadGate?.future;
        request.response.statusCode = uploadStatusCode;
        request.response.write(uploadStatusCode == 200 ? 'ok' : 'error');
        await request.response.close();
        return;
      }

      request.response.statusCode = 404;
      await request.response.close();
    } catch (_) {
      try {
        await request.response.close();
      } catch (_) {}
    }
  }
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
