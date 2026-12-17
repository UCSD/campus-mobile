import 'dart:io';

import 'package:campus_mobile_experimental/core/models/events.dart';
import 'package:campus_mobile_experimental/core/providers/events.dart';
import 'package:campus_mobile_experimental/core/services/events.dart';
import 'package:campus_mobile_experimental/core/utils/api_refresh_policy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory hiveDirectory;
  late DateTime now;
  late _FakeEventsService service;
  late ApiRefreshPolicy policy;
  late EventsDataProvider provider;

  setUp(() async {
    hiveDirectory = await Directory.systemTemp.createTemp('events_test_');
    Hive.init(hiveDirectory.path);
    now = DateTime(2026, 1, 1, 12);
    service = _FakeEventsService();
    policy = ApiRefreshPolicy.forTesting();
    provider = EventsDataProvider(service: service, policy: policy, clock: () => now);
  });

  tearDown(() async {
    provider.dispose();
    await Hive.close();
    if (hiveDirectory.existsSync()) await hiveDirectory.delete(recursive: true);
  });

  test('automatically refreshes events at most once every five minutes', () async {
    await provider.fetchEvents();
    expect(service.fetchCalls, 1);
    expect(provider.eventsModels.single.title, 'Campus News');

    now = now.add(const Duration(minutes: 4, seconds: 59));
    await provider.fetchEvents();
    expect(service.fetchCalls, 1);

    now = now.add(const Duration(seconds: 1));
    await provider.fetchEvents();
    expect(service.fetchCalls, 2);
  });

  test('manual reload refreshes immediately and restarts the automatic window', () async {
    await provider.fetchEvents();
    now = now.add(const Duration(minutes: 1));

    await provider.reload('events');
    expect(service.fetchCalls, 2);

    await provider.fetchEvents();
    expect(service.fetchCalls, 2);

    now = now.add(const Duration(minutes: 5));
    await provider.fetchEvents();
    expect(service.fetchCalls, 3);
  });

  test('failed automatic refreshes are throttled and can be retried manually', () async {
    service.shouldSucceed = false;
    await provider.fetchEvents();
    expect(service.fetchCalls, 1);
    expect(provider.error, 'offline');

    await provider.fetchEvents();
    expect(service.fetchCalls, 1);

    await provider.reload('events');
    expect(service.fetchCalls, 2);
  });

  test('remote override changes the automatic interval', () async {
    policy.applyRemoteConfig({'events': 1});
    await provider.fetchEvents();
    now = now.add(const Duration(minutes: 1));

    await provider.fetchEvents();
    expect(service.fetchCalls, 2);
  });
}

class _FakeEventsService extends EventsService {
  int fetchCalls = 0;
  bool shouldSucceed = true;

  @override
  Future<bool> fetchData() async {
    fetchCalls++;
    return shouldSucceed;
  }

  @override
  String? get error => shouldSucceed ? null : 'offline';

  @override
  List<EventModel>? get eventsModels => [
    EventModel(
      title: 'Campus News',
      startDate: DateTime(2026, 1, 1),
      endDate: DateTime(2026, 1, 2),
      imageHQ: '',
      imageThumb: '',
      id: 'event-1',
    ),
  ];
}
