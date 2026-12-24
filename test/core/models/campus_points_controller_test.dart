import 'dart:async';
import 'package:campus_mobile_experimental/core/models/esri_map_models/campus_points_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late CampusPointsController<String> points;
  late Map<String, List<Completer<List<String>>>> requests;

  setUp(() async {
    requests = {};
    points = CampusPointsController<String>(
      results: {},
      load: (key) {
        final request = Completer<List<String>>();
        requests.putIfAbsent(key, () => []).add(request);
        return request.future;
      },
    );
    points.configure(CampusPointsController.categoryKeys);
    await points.resume();
  });
  tearDown(() => points.dispose());

  test('enable loads the default once, then caches switches and remembers selection', () async {
    final first = points.setEnabled(true);
    expect(points.selectedKey, 'pointsOfInterest');
    expect(points.loading, isTrue);
    requests['pointsOfInterest']!.single.complete(['landmark']);
    await first;
    await points.select('pointsOfInterest');
    expect(requests['pointsOfInterest'], hasLength(1));
    final next = points.select('academicPoints');
    expect(points.selectedResults, isEmpty);
    requests['academicPoints']!.single.complete(['library']);
    await next;
    await points.select('pointsOfInterest');
    expect(points.selectedResults, ['landmark']);
    await points.setEnabled(false);
    expect(points.showsPoints, isFalse);
    await points.setEnabled(true);
    expect(requests['pointsOfInterest'], hasLength(1));
  });

  test('switching while hidden waits for Show on map and preserves the preference', () async {
    points.results['pointsOfInterest'] = ['landmark'];
    await points.setEnabled(true);
    await points.setShowOnMap(false);
    await points.select('studentResidentPoints');
    expect(points.enabled, isTrue);
    expect(points.showOnMap, isFalse);
    expect(requests, isEmpty);
    final showing = points.setShowOnMap(true);
    requests['studentResidentPoints']!.single.complete(['residence']);
    await showing;
    expect(points.selectedResults, ['residence']);
  });

  test('out-of-order results and errors cannot overwrite the latest category', () async {
    final old = points.setEnabled(true);
    final current = points.select('academicPoints');
    requests['academicPoints']!.single.complete(['library']);
    await current;
    requests['pointsOfInterest']!.single.completeError(StateError('stale'));
    await old;
    expect(points.selectedKey, 'academicPoints');
    expect(points.selectedResults, ['library']);
    expect(points.error, isNull);
    expect(points.loading, isFalse);
    expect(points.results.containsKey('pointsOfInterest'), isFalse);
  });

  test('reselecting an earlier pending category rejects its first response', () async {
    final first = points.setEnabled(true);
    final other = points.select('usefulPoints');
    final latest = points.select('pointsOfInterest');
    requests['pointsOfInterest']!.last.complete(['new']);
    await latest;
    requests['pointsOfInterest']!.first.complete(['old']);
    requests['usefulPoints']!.single.complete(['unused']);
    await Future.wait([first, other]);
    expect(points.selectedResults, ['new']);
    expect(points.results.keys, ['pointsOfInterest']);
  });

  test('disable during loading invalidates results and removes loading state', () async {
    final pending = points.setEnabled(true);
    await points.setEnabled(false);
    requests['pointsOfInterest']!.single.complete(['late']);
    await pending;
    expect(points.enabled, isFalse);
    expect(points.loading, isFalse);
    expect(points.results, isEmpty);
    expect(points.selectedKey, 'pointsOfInterest');
  });

  test('hiding during loading caches results without restoring visibility', () async {
    final pending = points.setEnabled(true);
    await points.setShowOnMap(false);
    requests['pointsOfInterest']!.single.complete(['landmark']);
    await pending;
    expect(points.showsPoints, isFalse);
    await points.setShowOnMap(true);
    expect(points.selectedResults, ['landmark']);
    expect(requests['pointsOfInterest'], hasLength(1));
  });

  test('empty success remains loaded, while failure is explicitly retryable', () async {
    final empty = points.setEnabled(true);
    requests['pointsOfInterest']!.single.complete([]);
    await empty;
    expect(points.enabled, isTrue);
    expect(points.hasLoaded, isTrue);
    await points.ensureLoaded();
    expect(requests['pointsOfInterest'], hasLength(1));
    final failed = points.select('usefulPoints');
    requests['usefulPoints']!.single.completeError(StateError('offline'));
    await failed;
    expect(points.error, isNotNull);
    await points.ensureLoaded();
    expect(requests['usefulPoints'], hasLength(1));
    final retry = points.ensureLoaded(retry: true);
    requests['usefulPoints']!.last.complete(['water']);
    await retry;
    expect(points.error, isNull);
    expect(points.selectedResults, ['water']);
  });

  test('runtime controls choose the first remaining category or disable all points', () async {
    points.results['pointsOfInterest'] = ['landmark'];
    await points.setEnabled(true);
    await points.setShowOnMap(false);
    points.configure(['studentResidentPoints', 'usefulPoints']);
    expect(points.selectedKey, 'usefulPoints');
    expect(points.showOnMap, isFalse);
    expect(points.results, isEmpty);
    points.configure([]);
    expect(points.enabled, isFalse);
    expect(points.selectedKey, isNull);
    await points.setEnabled(true);
    expect(points.enabled, isFalse);
  });

  test('runtime changes reject a pending disabled category', () async {
    final pending = points.setEnabled(true);
    points.configure(['academicPoints']);
    requests['pointsOfInterest']!.single.complete(['late']);
    await pending;
    expect(points.selectedKey, 'academicPoints');
    expect(points.results, isEmpty);
    expect(points.loading, isFalse);
  });

  test('restored hidden choice does not load on resume', () async {
    points.restore(enabled: true, showOnMap: false, selectedKey: 'academicPoints');
    points.suspend();
    await points.resume();
    expect(points.enabled, isTrue);
    expect(points.selectedKey, 'academicPoints');
    expect(points.showOnMap, isFalse);
    expect(requests, isEmpty);
  });

  test('suspend rejects unfinished work and resume restarts it once', () async {
    final old = points.setEnabled(true);
    points.suspend();
    requests['pointsOfInterest']!.first.complete(['late']);
    await old;
    expect(points.results, isEmpty);
    expect(points.loading, isFalse);
    final resumed = points.resume();
    final duplicate = points.resume();
    expect(requests['pointsOfInterest'], hasLength(2));
    requests['pointsOfInterest']!.last.complete(['ready']);
    await Future.wait([resumed, duplicate]);
    expect(points.selectedResults, ['ready']);
  });

  test('configuration normalizes restored unavailable selection even with unchanged controls', () {
    points.restore(enabled: true, showOnMap: false, selectedKey: 'removedCategory');
    points.configure(CampusPointsController.categoryKeys);
    expect(points.selectedKey, 'pointsOfInterest');
    expect(points.showOnMap, isFalse);
    points.configure([]);
    points.restore(enabled: true, showOnMap: true, selectedKey: 'academicPoints');
    points.configure([]);
    expect(points.enabled, isFalse);
    expect(points.selectedKey, isNull);
  });

  test('legacy multiple layers restore one category, and explicit disable overrides legacy visibility', () {
    points.restore(
      enabled: null,
      showOnMap: true,
      selectedKey: 'academicPoints',
      legacyVisibleLayers: ['pointsOfInterest', 'academicPoints'],
    );
    points.results.addAll({
      'pointsOfInterest': ['landmark'],
      'academicPoints': ['library'],
    });
    points.configure(CampusPointsController.categoryKeys);
    expect(points.displayedResults(), ['library']);
    points.restore(
      enabled: false,
      showOnMap: true,
      selectedKey: 'academicPoints',
      legacyVisibleLayers: ['academicPoints'],
    );
    expect(points.enabled, isFalse);
    expect(points.displayedResults(), isEmpty);
  });

  test('displayed results obey visibility, search suppression, selection, and marker budget', () async {
    points.results.addAll({
      'pointsOfInterest': List.generate(500, (i) => 'Point $i'),
      'academicPoints': ['library'],
    });
    await points.setEnabled(true);
    expect(points.displayedResults(), hasLength(250));
    expect(points.selectedResults, hasLength(500));
    expect(points.displayedResults(suppressed: true), isEmpty);
    await points.setShowOnMap(false);
    expect(points.displayedResults(), isEmpty);
    await points.select('academicPoints');
    await points.setShowOnMap(true);
    expect(points.displayedResults(), ['library']);
  });

  test('disposed controller ignores late completion and never notifies again', () async {
    final pending = points.setEnabled(true);
    var notifications = 0;
    points.addListener(() => notifications++);
    points.dispose();
    requests['pointsOfInterest']!.single.complete(['late']);
    await pending;
    expect(points.results, isEmpty);
    expect(notifications, 0);
    // Replace it so the shared tearDown only disposes a live controller.
    points = CampusPointsController<String>(results: {}, load: (_) async => []);
  });
}
