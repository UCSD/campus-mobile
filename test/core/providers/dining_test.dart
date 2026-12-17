import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:campus_mobile_experimental/core/models/location.dart';
import 'package:campus_mobile_experimental/core/providers/dining.dart';
import 'package:campus_mobile_experimental/core/utils/api_refresh_policy.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory hiveDirectory;

  setUp(() async {
    hiveDirectory = await Directory.systemTemp.createTemp('dining_cache_test_');
    Hive.init(hiveDirectory.path);
  });

  tearDown(() async {
    await Hive.close();
    if (hiveDirectory.existsSync()) await hiveDirectory.delete(recursive: true);
  });

  test('cached locations are applied before any network call', () async {
    await _seedCache(_diningJson('Cached Commons'));

    final provider = DiningDataProvider();
    expect(provider.hasData, isFalse);

    await provider.loadFromCache();

    expect(provider.hasData, isTrue);
    expect(provider.isLoading, isFalse);
    expect(provider.error, isNull);
    expect(provider.lastUpdated, isNull);
    expect(provider.diningModels.single.name, 'Cached Commons');
    provider.dispose();
  });

  test('a missing cache is not an error and leaves the provider uninitialized', () async {
    final provider = DiningDataProvider();

    await provider.loadFromCache();

    expect(provider.hasData, isFalse);
    expect(provider.error, isNull);
    expect(provider.diningModels, isEmpty);
    provider.dispose();
  });

  test('an unreadable cache is treated as a cache miss', () async {
    final box = await Hive.openBox('DiningModel');
    await box.put('DiningModel', '{this is not dining json');

    final provider = DiningDataProvider();

    await provider.loadFromCache();

    expect(provider.hasData, isFalse);
    expect(provider.error, isNull);
    provider.dispose();
  });

  test('an older payload without regularHours is treated as a cache miss', () async {
    final box = await Hive.openBox('DiningModel');
    await box.put(
      'DiningModel',
      jsonEncode([
        {'name': 'Legacy Location'},
      ]),
    );

    final provider = DiningDataProvider();

    await provider.loadFromCache();

    expect(provider.hasData, isFalse);
    expect(provider.error, isNull);
    provider.dispose();
  });

  test('cached distances are recomputed instead of trusted', () async {
    final box = await Hive.openBox('DiningModel');
    await box.put(
      'DiningModel',
      jsonEncode([
        {
          'id': '1',
          'name': 'Cached Commons',
          'paymentFilterTypes': 'Triton Cash',
          'regularHours': <String, dynamic>{},
          'coords': {'lat': '32.88', 'lon': '-117.24'},
          'distance': 42.0,
        },
      ]),
    );

    final provider = DiningDataProvider();
    await provider.loadFromCache();

    /// Without coordinates there is no distance to show, regardless of what
    /// the cached payload claims.
    expect(provider.diningModels.single.distance, isNull);

    provider.coordinates = Coordinates(lat: 32.87, lon: -117.23);
    provider.populateDistances();

    final double? distance = provider.diningModels.single.distance;
    expect(distance, isNotNull);
    expect(distance, isNot(42.0));
    expect(distance, greaterThan(0));
    provider.dispose();
  });

  test('cached entries without a name are skipped', () async {
    await _seedCache(
      jsonEncode([
        {'id': '1', 'name': 'Cached Commons', 'paymentFilterTypes': 'Triton Cash', 'regularHours': <String, dynamic>{}},
        {'id': '2', 'name': '', 'paymentFilterTypes': 'Triton Cash', 'regularHours': <String, dynamic>{}},
      ]),
    );

    final provider = DiningDataProvider();
    await provider.loadFromCache();

    expect(provider.diningModels.map((model) => model.name), ['Cached Commons']);
    provider.dispose();
  });

  test('creating a provider does not issue a request by itself', () async {
    await _withDiningServer((fixture) async {
      final provider = DiningDataProvider();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      /// The service no longer fetches from its constructor, so a launch has
      /// exactly one /locations request (the one the provider starts).
      expect(fixture.requestCount, 0);
      provider.dispose();
    });
  });
  test('network data replaces the cache, updates lastUpdated, and persists', () async {
    await _withDiningServer((fixture) async {
      await _seedCache(_diningJson('Cached Commons'));

      final provider = DiningDataProvider();
      await provider.loadFromCache();
      expect(provider.diningModels.single.name, 'Cached Commons');
      expect(provider.isLoading, isFalse);
      int notifications = 0;
      provider.addListener(() => notifications++);

      final Future<void> refresh = provider.fetchDiningLocations();

      /// Cached rows stay on screen while the refresh is in flight.
      expect(provider.hasData, isTrue);
      expect(provider.isLoading, isFalse);
      expect(notifications, 0);

      await refresh;

      expect(fixture.requestCount, 1);
      expect(provider.diningModels.single.name, 'Fresh Commons');
      expect(provider.error, isNull);
      expect(provider.lastUpdated, isNotNull);
      expect(provider.isLoading, isFalse);
      expect(notifications, 1);

      final box = await Hive.openBox('DiningModel');
      final cached = box.get('DiningModel') as String;
      expect((jsonDecode(cached) as List<dynamic>).single['name'], 'Fresh Commons');
      provider.dispose();
    });
  });

  for (final hasCachedData in [false, true]) {
    test('serialization failure still applies fresh locations (cached: $hasCachedData)', () async {
      await _withDiningServer((fixture) async {
        final provider = DiningDataProvider();
        addTearDown(provider.dispose);
        final validBody = fixture.body;
        if (hasCachedData) await provider.fetchDiningLocations(force: true);

        final box = await Hive.openBox('DiningModel');
        final previousCache = box.get('DiningModel');
        final locations = jsonDecode(validBody) as List<dynamic>;
        locations.add({
          'id': 'unknown',
          'name': 'Unknown Coordinates',
          'paymentFilterTypes': 'Triton Cash',
          'regularHours': <String, dynamic>{},
          'coords': {'lat': 'NaN', 'lon': '-117.24'},
        });
        fixture.body = jsonEncode(locations);

        await provider.fetchDiningLocations(force: true);

        expect(provider.hasData, isTrue);
        expect(provider.diningModels.map((model) => model.name), ['Fresh Commons', 'Unknown Coordinates']);
        expect(provider.diningModels.last.coordinates?.isUsable, isFalse);
        expect(provider.diningModels.last.distance, isNull);
        expect(provider.error, isNull);
        expect(provider.isLoading, isFalse);
        expect(provider.lastUpdated, isNotNull);
        expect(box.get('DiningModel'), previousCache);

        // Returning to the prior payload must replace the unserializable data.
        fixture.body = validBody;
        await provider.fetchDiningLocations(force: true);
        expect(provider.diningModels.single.name, 'Fresh Commons');
        expect(box.get('DiningModel'), isNotNull);
      });
    });
  }

  test('an empty fetch keeps cached locations visible without an error', () async {
    await _withDiningServer((fixture) async {
      await _seedCache(_diningJson('Cached Commons'));
      fixture.body = '[]';

      final provider = DiningDataProvider();
      await provider.loadFromCache();
      int notifications = 0;
      provider.addListener(() => notifications++);

      await provider.fetchDiningLocations();

      expect(provider.diningModels.single.name, 'Cached Commons');
      expect(provider.error, isNull);
      expect(provider.lastUpdated, isNull);
      expect(notifications, 0);

      final box = await Hive.openBox('DiningModel');
      expect(jsonDecode(box.get('DiningModel') as String), hasLength(1));
      provider.dispose();
    });
  });

  test('a failed refresh keeps cached locations visible without an error', () async {
    await _withDiningServer((fixture) async {
      await _seedCache(_diningJson('Cached Commons'));
      fixture.statusCode = 500;

      final provider = DiningDataProvider();
      await provider.loadFromCache();
      int notifications = 0;
      provider.addListener(() => notifications++);

      await provider.fetchDiningLocations();

      expect(provider.diningModels.single.name, 'Cached Commons');
      expect(provider.error, isNull);
      expect(provider.isLoading, isFalse);
      expect(notifications, 0);
      provider.dispose();
    });
  });

  test('a failed first fetch surfaces the service error', () async {
    await _withDiningServer((fixture) async {
      fixture.statusCode = 500;

      final provider = DiningDataProvider();
      final loadingStates = <bool>[];
      provider.addListener(() => loadingStates.add(provider.isLoading));

      await provider.fetchDiningLocations();

      expect(provider.hasData, isFalse);
      expect(provider.error, contains('500'));
      expect(provider.isLoading, isFalse);
      expect(loadingStates, [true, false]);
      provider.dispose();
    });
  });

  test('filters apply to cached locations', () async {
    await _seedCache(
      jsonEncode([
        {'id': '1', 'name': 'Cash Only Cafe', 'paymentFilterTypes': 'Cash', 'regularHours': <String, dynamic>{}},
        {
          'id': '2',
          'name': 'Dining Dollars Spot',
          'paymentFilterTypes': 'Dining Dollars',
          'regularHours': <String, dynamic>{},
        },
      ]),
    );

    final provider = DiningDataProvider();
    await provider.loadFromCache();

    expect(provider.filteredDiningModels, hasLength(2));

    provider.toggleFilterType('Cash');

    expect(provider.filteredDiningModels.map((model) => model.name), ['Dining Dollars Spot']);
    provider.dispose();
  });

  test('identical payloads skip the redundant apply', () async {
    await _withDiningServer((fixture) async {
      final provider = DiningDataProvider();
      final loadingStates = <bool>[];
      provider.addListener(() => loadingStates.add(provider.isLoading));

      await provider.fetchDiningLocations(force: true);
      final DateTime? firstUpdated = provider.lastUpdated;
      expect(firstUpdated, isNotNull);
      expect(loadingStates, [true, false]);
      loadingStates.clear();

      await Future<void>.delayed(const Duration(milliseconds: 5));
      await provider.fetchDiningLocations(force: true);

      expect(fixture.requestCount, 2);
      expect(provider.lastUpdated, firstUpdated);
      expect(loadingStates, isEmpty);
      provider.dispose();
    });
  });

  test('overlapping fetches issue a single request', () async {
    await _withDiningServer((fixture) async {
      fixture.requestStarted = Completer<void>();
      fixture.responseGate = Completer<void>();

      final provider = DiningDataProvider();
      final Future<void> first = provider.fetchDiningLocations(force: true);
      await fixture.requestStarted!.future.timeout(const Duration(seconds: 5));

      final Future<void> second = provider.fetchDiningLocations(force: true);
      fixture.responseGate!.complete();
      await Future.wait([first, second]);

      expect(fixture.requestCount, 1);
      expect(provider.isLoading, isFalse);
      expect(provider.diningModels.single.name, 'Fresh Commons');
      provider.dispose();
    });
  });

  test('automatic refreshes are limited to once every ten minutes and manual reloads bypass the limit', () async {
    var now = DateTime(2026, 1, 1, 12);
    await _withDiningServer((fixture) async {
      final provider = DiningDataProvider(policy: ApiRefreshPolicy.forTesting(), clock: () => now);
      addTearDown(provider.dispose);

      await provider.fetchDiningLocations();
      expect(fixture.requestCount, 1);

      now = now.add(const Duration(minutes: 9, seconds: 59));
      await provider.fetchDiningLocations();
      expect(fixture.requestCount, 1);

      now = now.add(const Duration(seconds: 1));
      await provider.fetchDiningLocations();
      expect(fixture.requestCount, 2);

      now = now.add(const Duration(minutes: 1));
      await provider.fetchDiningLocations(force: true);
      expect(fixture.requestCount, 3);

      await provider.fetchDiningLocations();
      expect(fixture.requestCount, 3);

      now = now.add(const Duration(minutes: 10));
      await provider.fetchDiningLocations();
      expect(fixture.requestCount, 4);
    });
  });
}

String _diningJson(String name) => jsonEncode([
  {
    'id': name,
    'name': name,
    'description': '',
    'location': '',
    'address': '',
    'tel': '',
    'paymentOptions': <String>[],
    'paymentFilterTypes': 'Triton Cash, Dining Dollars',
    'regularHours': <String, dynamic>{},
    'coords': {'lat': '32.88', 'lon': '-117.24'},
  },
]);

Future<void> _seedCache(String json) async {
  final box = await Hive.openBox('DiningModel');
  await box.put('DiningModel', json);
}

// Use loopback HTTP to exercise the real service without production endpoints.
// Flutter otherwise blocks test HTTP.
class _LocalHttpOverrides extends HttpOverrides {}

Future<void> _withDiningServer(Future<void> Function(_DiningFixture) verify) => HttpOverrides.runZoned(() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  dotenv.testLoad(fileInput: 'DEFAULT_TIMEOUT=5000\nDINING_BASE_ENDPOINT=http://127.0.0.1:${server.port}');
  final fixture = _DiningFixture();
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

class _DiningFixture {
  int statusCode = 200;
  int requestCount = 0;
  String body = _diningJson('Fresh Commons');
  Completer<void>? requestStarted;
  Completer<void>? responseGate;
}
