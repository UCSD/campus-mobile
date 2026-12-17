import 'package:campus_mobile_experimental/core/models/shuttle_arrival.dart';
import 'package:campus_mobile_experimental/core/models/shuttle_stop.dart';
import 'package:campus_mobile_experimental/core/providers/shuttle.dart';
import 'package:campus_mobile_experimental/core/services/shuttle.dart';
import 'package:campus_mobile_experimental/core/utils/api_refresh_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DateTime now;
  late _FakeShuttleService service;
  late ShuttleDataProvider provider;

  setUp(() {
    now = DateTime(2026, 1, 1, 12);
    service = _FakeShuttleService();
    provider = ShuttleDataProvider(service: service, policy: ApiRefreshPolicy.forTesting(), clock: () => now);
  });

  tearDown(() => provider.dispose());

  test('automatically refreshes shuttle data at most once every minute', () async {
    await provider.fetchStops(true);
    expect(service.fetchCalls, 1);

    now = now.add(const Duration(seconds: 59));
    await provider.fetchStops(true);
    expect(service.fetchCalls, 1);

    now = now.add(const Duration(seconds: 1));
    await provider.fetchStops(true);
    expect(service.fetchCalls, 2);
  });

  test('forced refresh bypasses the limit and restarts the automatic window', () async {
    await provider.fetchStops(true);
    now = now.add(const Duration(seconds: 10));

    await provider.fetchStops(true, force: true);
    expect(service.fetchCalls, 2);

    await provider.fetchStops(true);
    expect(service.fetchCalls, 2);

    now = now.add(const Duration(minutes: 1));
    await provider.fetchStops(true);
    expect(service.fetchCalls, 3);
  });
}

class _FakeShuttleService extends ShuttleService {
  int fetchCalls = 0;

  @override
  Future<bool> fetchData() async {
    fetchCalls++;
    return true;
  }

  @override
  List<ShuttleStopModel> get data => [ShuttleStopModel(lat: 32.88, lon: -117.24, id: 1, name: 'Central Campus')];

  @override
  Future<List<ArrivingShuttle>> getArrivingInformation(dynamic stopId) async => [];
}
