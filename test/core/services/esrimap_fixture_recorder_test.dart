import 'dart:convert';

import 'package:campus_mobile_experimental/core/services/esri_map_services/esrimap_fixture_recorder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final start = DateTime.utc(2026, 1, 1, 12);

  void addFix(int sampleMs, int receivedMs, {bool lastKnown = false, double verticalAccuracy = 3}) =>
      EsriMapFixtureRecorder.addFix(
        x: -117.2376,
        y: 32.8781,
        wkid: 4326,
        timestamp: start.add(Duration(milliseconds: sampleMs)),
        receivedAt: start.add(Duration(milliseconds: receivedMs)),
        horizontalAccuracy: 5,
        verticalAccuracy: verticalAccuracy,
        speed: 1.4,
        course: 90,
        lastKnown: lastKnown,
      );

  test('recording round-trips through JSON and replays in order with relative timing', () {
    EsriMapFixtureRecorder.startRecording({'travelMode': 'Walking', 'maneuvers': <Object>[]}, now: start);
    addFix(-30000, 0, lastKnown: true);
    addFix(1000, 1050, verticalAccuracy: double.nan);
    addFix(4000, 4020);

    final decoded = jsonDecode(EsriMapFixtureRecorder.encodeRecording()!) as Map<String, dynamic>;
    final fixes = (decoded['fixes'] as List).cast<Map<String, dynamic>>();

    expect(decoded['formatVersion'], 1);
    expect(decoded['route'], {'travelMode': 'Walking', 'maneuvers': <Object>[]});
    expect(fixes.map((f) => f['sampleOffsetMs']), [-30000, 1000, 4000]);
    expect(fixes.map((f) => f['receivedOffsetMs']), [0, 1050, 4020]);
    expect(fixes.map((f) => f['lastKnown']), [true, false, false]);
    expect(fixes[1]['verticalAccuracyMeters'], isNull);
    expect(fixes[2], {
      'x': -117.2376,
      'y': 32.8781,
      'wkid': 4326,
      'sampleOffsetMs': 4000,
      'receivedOffsetMs': 4020,
      'horizontalAccuracyMeters': 5.0,
      'verticalAccuracyMeters': 3.0,
      'speedMetersPerSecond': 1.4,
      'courseDegrees': 90.0,
      'lastKnown': false,
    });
    expect(jsonEncode(decoded), contains('Offset'));
    expect(jsonEncode(decoded), isNot(contains('2026')));
  });

  test('a new recording discards old fixes and the fix count stays bounded', () {
    EsriMapFixtureRecorder.startRecording({'travelMode': 'Walking'}, now: start);
    for (var i = 0; i < EsriMapFixtureRecorder.MAX_FIXES + 5; i++) {
      addFix(i, i);
    }
    var fixes = (jsonDecode(EsriMapFixtureRecorder.encodeRecording()!) as Map<String, dynamic>)['fixes'] as List;
    expect(fixes, hasLength(EsriMapFixtureRecorder.MAX_FIXES));

    EsriMapFixtureRecorder.startRecording({'travelMode': 'Walking'}, now: start);
    fixes = (jsonDecode(EsriMapFixtureRecorder.encodeRecording()!) as Map<String, dynamic>)['fixes'] as List;
    expect(fixes, isEmpty);
  });
}
