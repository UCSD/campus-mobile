import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:campus_mobile_experimental/core/models/news.dart';
import 'package:campus_mobile_experimental/core/providers/news.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory hiveDirectory;

  setUp(() async {
    hiveDirectory = await Directory.systemTemp.createTemp('news_cache_test_');
    Hive.init(hiveDirectory.path);
  });

  tearDown(() async {
    await Hive.close();
    if (hiveDirectory.existsSync()) await hiveDirectory.delete(recursive: true);
  });

  test('cached news is applied before any network call', () async {
    final box = await Hive.openBox('NewsModel');
    await box.put('NewsModel', newsModelToJson(_newsModel('Cached story')));

    final provider = NewsDataProvider();
    expect(provider.hasData, isFalse);

    await provider.loadFromCache();

    expect(provider.hasData, isTrue);
    expect(provider.isLoading, isFalse);
    expect(provider.error, isNull);
    expect(provider.lastUpdated, isNull);
    expect(provider.newsModels.items.single.title, 'Cached story');
    expect(provider.newsModels.items.single.description, 'Body copy.');
    provider.dispose();
  });

  test('a missing cache is not an error and leaves the provider uninitialized', () async {
    final provider = NewsDataProvider();

    await provider.loadFromCache();

    expect(provider.hasData, isFalse);
    expect(provider.error, isNull);
    expect(provider.newsModels.items, isEmpty);
    provider.dispose();
  });

  test('an unreadable cache is treated as a cache miss', () async {
    final box = await Hive.openBox('NewsModel');
    await box.put('NewsModel', '{this is not news json');

    final provider = NewsDataProvider();

    await provider.loadFromCache();

    expect(provider.hasData, isFalse);
    expect(provider.error, isNull);
    provider.dispose();
  });

  test('network data replaces the cached story, updates lastUpdated, and persists', () async {
    await _withNewsServer((fixture) async {
      await _seedCache(_newsModel('Cached story'));

      final provider = NewsDataProvider();
      await provider.loadFromCache();
      expect(provider.newsModels.items.single.title, 'Cached story');

      await provider.fetchNews();

      expect(fixture.requestCount, 1);
      expect(provider.newsModels.items.single.title, 'Fresh story');
      expect(provider.error, isNull);
      expect(provider.lastUpdated, isNotNull);
      expect(provider.isLoading, isFalse);

      final box = await Hive.openBox('NewsModel');
      final cached = box.get('NewsModel') as String;
      expect(newsModelFromJson(cached).items.single.title, 'Fresh story');
      provider.dispose();
    });
  });

  test('an empty fetch keeps the cached story visible without an error', () async {
    await _withNewsServer((fixture) async {
      await _seedCache(_newsModel('Cached story'));
      fixture.body = '{"items":[]}';

      final provider = NewsDataProvider();
      await provider.loadFromCache();

      await provider.fetchNews();

      expect(provider.newsModels.items.single.title, 'Cached story');
      expect(provider.error, isNull);
      expect(provider.lastUpdated, isNull);
      provider.dispose();
    });
  });

  test('an empty fetch with nothing displayed shows the empty state', () async {
    await _withNewsServer((fixture) async {
      fixture.body = '{"items":[]}';

      final provider = NewsDataProvider();
      await provider.fetchNews();

      expect(provider.hasData, isFalse);
      expect(provider.error, 'No articles found.');
      expect(provider.isLoading, isFalse);
      provider.dispose();
    });
  });

  test('a failed refresh keeps the cached story visible without an error', () async {
    await _withNewsServer((fixture) async {
      await _seedCache(_newsModel('Cached story'));
      fixture.statusCode = 500;

      final provider = NewsDataProvider();
      await provider.loadFromCache();

      await provider.fetchNews();

      expect(provider.newsModels.items.single.title, 'Cached story');
      expect(provider.error, isNull);
      expect(provider.lastUpdated, isNull);
      provider.dispose();
    });
  });

  test('a failed first fetch surfaces the service error', () async {
    await _withNewsServer((fixture) async {
      fixture.statusCode = 500;

      final provider = NewsDataProvider();
      await provider.fetchNews();

      expect(provider.hasData, isFalse);
      expect(provider.error, contains('500'));
      expect(provider.isLoading, isFalse);
      provider.dispose();
    });
  });

  test('reload marks only the requested card as refreshing', () async {
    await _withNewsServer((fixture) async {
      fixture.requestStarted = Completer<void>();
      fixture.responseGate = Completer<void>();

      final provider = NewsDataProvider();
      final refresh = provider.reload('news');
      await fixture.requestStarted!.future.timeout(const Duration(seconds: 5));

      expect(provider.isRefreshing('news'), isTrue);
      expect(provider.isRefreshing('dining'), isFalse);
      expect(provider.isLoading, isTrue);

      fixture.responseGate!.complete();
      await refresh;

      expect(provider.isRefreshing('news'), isFalse);
      expect(provider.isLoading, isFalse);
      expect(provider.newsModels.items.single.title, 'Fresh story');
      provider.dispose();
    });
  });

  test('overlapping fetches issue a single request', () async {
    await _withNewsServer((fixture) async {
      fixture.requestStarted = Completer<void>();
      fixture.responseGate = Completer<void>();

      final provider = NewsDataProvider();
      final first = provider.fetchNews();
      await fixture.requestStarted!.future.timeout(const Duration(seconds: 5));

      final second = provider.fetchNews();
      fixture.responseGate!.complete();
      await Future.wait([first, second]);

      expect(fixture.requestCount, 1);
      expect(provider.isLoading, isFalse);
      expect(provider.newsModels.items.single.title, 'Fresh story');
      provider.dispose();
    });
  });
}

NewsModel _newsModel(String title) => NewsModel(
  items: [
    Item(
      date: DateTime.utc(2026, 12, 1),
      title: title,
      description: ' Body copy. ',
      link: 'https://example.com/article',
      image: 'https://example.com/article.jpg',
    ),
  ],
);

Future<void> _seedCache(NewsModel model) async {
  final box = await Hive.openBox('NewsModel');
  await box.put('NewsModel', newsModelToJson(model));
}

String _newsJson(String title) => jsonEncode({
  'items': [
    {
      'date': '2026-12-01T00:00:00.000Z',
      'title': title,
      'description': ' Body copy. ',
      'link': 'https://example.com/article',
      'image': 'https://example.com/article.jpg',
    },
  ],
});

// Use loopback HTTP to exercise the real service without production endpoints.
// Flutter otherwise blocks test HTTP.
class _LocalHttpOverrides extends HttpOverrides {}

Future<void> _withNewsServer(Future<void> Function(_NewsFixture) verify) => HttpOverrides.runZoned(() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  dotenv.testLoad(fileInput: 'DEFAULT_TIMEOUT=5000\nNEWS_ENDPOINT=http://127.0.0.1:${server.port}/news');
  final fixture = _NewsFixture();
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

class _NewsFixture {
  int statusCode = 200;
  int requestCount = 0;
  String body = _newsJson('Fresh story');
  Completer<void>? requestStarted;
  Completer<void>? responseGate;
}
