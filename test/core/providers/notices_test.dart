import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:campus_mobile_experimental/core/models/notices.dart';
import 'package:campus_mobile_experimental/core/providers/notices.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory hiveDirectory;

  setUp(() async {
    hiveDirectory = await Directory.systemTemp.createTemp('notices_cache_test_');
    Hive.init(hiveDirectory.path);
  });

  tearDown(() async {
    await Hive.close();
    if (hiveDirectory.existsSync()) await hiveDirectory.delete(recursive: true);
  });

  test('cached banner is applied before any network call', () async {
    await _seedCache(_noticeModel('Cached banner'));

    final provider = NoticesDataProvider();
    expect(provider.hasData, isFalse);

    await provider.loadFromCache();

    expect(provider.hasData, isTrue);
    expect(provider.isLoading, isFalse);
    expect(provider.error, isNull);
    expect(provider.lastUpdated, isNull);
    expect(provider.noticesModel.single.title, 'Cached banner');
    expect(provider.noticesModel.single.imageUrl, 'https://example.com/banner.png');
    expect(provider.noticesModel.single.link, 'https://example.com/notice');
    provider.dispose();
  });

  test('a missing cache is not an error and leaves the provider uninitialized', () async {
    final provider = NoticesDataProvider();

    await provider.loadFromCache();

    expect(provider.hasData, isFalse);
    expect(provider.error, isNull);
    expect(provider.noticesModel, isEmpty);
    provider.dispose();
  });

  test('an unreadable cache is treated as a cache miss', () async {
    final box = await Hive.openBox(NoticesDataProvider.cacheBoxName);
    await box.put(NoticesDataProvider.cacheKey, '{this is not notice json');

    final provider = NoticesDataProvider();

    await provider.loadFromCache();

    expect(provider.hasData, isFalse);
    expect(provider.error, isNull);
    provider.dispose();
  });

  test('network data replaces the cached banner, updates lastUpdated, and persists', () async {
    await _withNoticesServer((fixture) async {
      await _seedCache(_noticeModel('Cached banner'));

      final provider = NoticesDataProvider();
      await provider.loadFromCache();
      expect(provider.noticesModel.single.title, 'Cached banner');

      await provider.fetchNotices();

      expect(fixture.requestCount, 1);
      expect(provider.noticesModel.single.title, 'Fresh banner');
      expect(provider.error, isNull);
      expect(provider.lastUpdated, isNotNull);
      expect(provider.isLoading, isFalse);

      final box = await Hive.openBox(NoticesDataProvider.cacheBoxName);
      final cached = box.get(NoticesDataProvider.cacheKey) as String;
      expect(noticesModelFromJson(cached).single.title, 'Fresh banner');
      provider.dispose();
    });
  });

  test('an empty fetch retires the banner, caches the empty list, and survives a restart', () async {
    await _withNoticesServer((fixture) async {
      await _seedCache(_noticeModel('Cached banner'));
      fixture.body = '[]';

      final provider = NoticesDataProvider();
      await provider.loadFromCache();
      expect(provider.noticesModel.single.title, 'Cached banner');

      await provider.fetchNotices();

      expect(provider.hasData, isTrue);
      expect(provider.noticesModel, isEmpty);
      expect(provider.error, isNull);
      expect(provider.lastUpdated, isNotNull);

      final box = await Hive.openBox(NoticesDataProvider.cacheBoxName);
      expect(box.get(NoticesDataProvider.cacheKey), '[]');

      /// The retracted banner must not come back on the next cold start.
      final restarted = NoticesDataProvider();
      await restarted.loadFromCache();
      expect(restarted.hasData, isTrue);
      expect(restarted.noticesModel, isEmpty);
      restarted.dispose();
      provider.dispose();
    });
  });

  test('an empty fetch with no banner shown leaves the screen clean', () async {
    await _withNoticesServer((fixture) async {
      fixture.body = '[]';

      final provider = NoticesDataProvider();
      await provider.fetchNotices();

      expect(provider.hasData, isTrue);
      expect(provider.noticesModel, isEmpty);
      expect(provider.error, isNull);
      expect(provider.isLoading, isFalse);
      provider.dispose();
    });
  });

  test('a failed refresh keeps the cached banner visible without an error', () async {
    await _withNoticesServer((fixture) async {
      await _seedCache(_noticeModel('Cached banner'));
      fixture.statusCode = 500;

      final provider = NoticesDataProvider();
      await provider.loadFromCache();

      await provider.fetchNotices();

      expect(provider.noticesModel.single.title, 'Cached banner');
      expect(provider.error, isNull);
      expect(provider.lastUpdated, isNull);
      provider.dispose();
    });
  });

  test('a failed first fetch surfaces the service error', () async {
    await _withNoticesServer((fixture) async {
      fixture.statusCode = 500;

      final provider = NoticesDataProvider();
      await provider.fetchNotices();

      expect(provider.hasData, isFalse);
      expect(provider.error, contains('500'));
      expect(provider.isLoading, isFalse);
      provider.dispose();
    });
  });

  test('unchanged API data is not re-applied or re-cached', () async {
    await _withNoticesServer((fixture) async {
      await _seedCache(_noticeModel('Fresh banner'));

      final provider = NoticesDataProvider();
      await provider.loadFromCache();

      await provider.fetchNotices();

      expect(fixture.requestCount, 1);
      expect(provider.lastUpdated, isNull);
      expect(provider.noticesModel.single.title, 'Fresh banner');
      provider.dispose();
    });
  });

  test('overlapping fetches issue a single request', () async {
    await _withNoticesServer((fixture) async {
      fixture.requestStarted = Completer<void>();
      fixture.responseGate = Completer<void>();

      final provider = NoticesDataProvider();
      final first = provider.fetchNotices();
      await fixture.requestStarted!.future.timeout(const Duration(seconds: 5));

      final second = provider.fetchNotices();
      fixture.responseGate!.complete();
      await Future.wait([first, second]);

      expect(fixture.requestCount, 1);
      expect(provider.isLoading, isFalse);
      expect(provider.noticesModel.single.title, 'Fresh banner');
      provider.dispose();
    });
  });
}

NoticesModel _noticeModel(String title) =>
    NoticesModel(title: title, imageUrl: 'https://example.com/banner.png', link: 'https://example.com/notice');

Future<void> _seedCache(NoticesModel notice) async {
  final box = await Hive.openBox(NoticesDataProvider.cacheBoxName);
  await box.put(NoticesDataProvider.cacheKey, noticesModelToJson([notice]));
}

String _noticesJson(String title) => jsonEncode([
  {
    noticeTitleKey: title,
    noticeBannerImageKey: 'https://example.com/banner.png',
    noticeBannerLinkKey: 'https://example.com/notice',
  },
]);

// Use loopback HTTP to exercise the real service without production endpoints.
// Flutter otherwise blocks test HTTP.
class _LocalHttpOverrides extends HttpOverrides {}

Future<void> _withNoticesServer(Future<void> Function(_NoticesFixture) verify) => HttpOverrides.runZoned(() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  dotenv.testLoad(fileInput: 'DEFAULT_TIMEOUT=5000\nNOTICES_ENDPOINT=http://127.0.0.1:${server.port}/notices');
  final fixture = _NoticesFixture();
  server.listen((request) async {
    fixture.requestCount++;
    final started = fixture.requestStarted;
    if (started != null && !started.isCompleted) started.complete();
    await fixture.responseGate?.future;
    request.response.statusCode = fixture.statusCode;
    request.response.headers.contentType = ContentType.json;
    request.response.write(fixture.body);
    await request.response.close();
  });
  try {
    await verify(fixture);
  } finally {
    await server.close(force: true);
    dotenv.clean();
  }
}, createHttpClient: (context) => _LocalHttpOverrides().createHttpClient(context));

class _NoticesFixture {
  int statusCode = 200;
  int requestCount = 0;
  String body = _noticesJson('Fresh banner');
  Completer<void>? requestStarted;
  Completer<void>? responseGate;
}
