import 'dart:io';
import 'dart:convert';

import 'package:campus_mobile_experimental/core/utils/api_refresh_policy.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('defines the requested default refresh limits', () {
    final policy = ApiRefreshPolicy.forTesting();

    expect(policy.intervalFor(ApiRefreshFeature.events), const Duration(minutes: 5));
    expect(policy.intervalFor(ApiRefreshFeature.shuttle), const Duration(minutes: 1));
    expect(policy.intervalFor(ApiRefreshFeature.parking), const Duration(minutes: 1));
    expect(policy.intervalFor(ApiRefreshFeature.dining), const Duration(minutes: 10));
    expect(policy.intervalFor(ApiRefreshFeature.classes), const Duration(minutes: 30));
    expect(policy.intervalFor(ApiRefreshFeature.studentId), const Duration(hours: 1));
    expect(policy.intervalFor(ApiRefreshFeature.staffId), const Duration(hours: 1));
  });

  test('remote overrides update valid limits and ignore invalid values', () {
    final policy = ApiRefreshPolicy.forTesting();

    policy.applyRemoteConfig({'events': 12, 'shuttle': '2', 'student_id': 3, 'dining': 0, 'parking': 'invalid'});

    expect(policy.intervalFor(ApiRefreshFeature.events), const Duration(minutes: 12));
    expect(policy.intervalFor(ApiRefreshFeature.shuttle), const Duration(minutes: 2));
    expect(policy.intervalFor(ApiRefreshFeature.studentId), const Duration(minutes: 3));
    expect(policy.intervalFor(ApiRefreshFeature.dining), const Duration(minutes: 10));
    expect(policy.intervalFor(ApiRefreshFeature.parking), const Duration(minutes: 1));

    policy.resetToDefaults();
    expect(policy.intervalFor(ApiRefreshFeature.events), const Duration(minutes: 5));
  });

  test('gate blocks automatic calls inside the interval and allows manual force', () {
    var now = DateTime(2026, 1, 1, 12);
    final gate = ApiRefreshGate(() => const Duration(minutes: 5), clock: () => now);

    expect(gate.tryAcquire(), isTrue);
    now = now.add(const Duration(minutes: 4, seconds: 59));
    expect(gate.tryAcquire(), isFalse);
    expect(gate.tryAcquire(force: true), isTrue);
    expect(gate.tryAcquire(), isFalse);
    now = now.add(const Duration(minutes: 5));
    expect(gate.tryAcquire(), isTrue);

    gate.reset();
    expect(gate.tryAcquire(), isTrue);
  });

  test('config service applies overrides from the configured endpoint', () async {
    await _withConfigServer(jsonEncode({'events': 12, 'shuttle': '2', 'student_id': 3}), () async {
      final policy = ApiRefreshPolicy.forTesting();
      await ApiRefreshConfigService(policy: policy).load();

      expect(policy.intervalFor(ApiRefreshFeature.events), const Duration(minutes: 12));
      expect(policy.intervalFor(ApiRefreshFeature.shuttle), const Duration(minutes: 2));
      expect(policy.intervalFor(ApiRefreshFeature.studentId), const Duration(minutes: 3));
    });
  });

  test('config service keeps defaults when remote config fails', () async {
    await _withConfigServer('not json', () async {
      final policy = ApiRefreshPolicy.forTesting();
      await ApiRefreshConfigService(policy: policy).load();

      expect(policy.intervalFor(ApiRefreshFeature.events), const Duration(minutes: 5));
    });
  });
}

class _LocalHttpOverrides extends HttpOverrides {}

Future<void> _withConfigServer(String body, Future<void> Function() verify) => HttpOverrides.runZoned(() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) async {
    request.response.headers.contentType = ContentType.json;
    request.response.write(body);
    await request.response.close();
  });
  dotenv.testLoad(fileInput: '${ApiRefreshPolicy.endpointKey}=http://127.0.0.1:${server.port}/config');
  try {
    await verify();
  } finally {
    await server.close(force: true);
    dotenv.clean();
  }
}, createHttpClient: (context) => _LocalHttpOverrides().createHttpClient(context));
