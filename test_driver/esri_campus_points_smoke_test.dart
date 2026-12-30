import 'dart:convert';
import 'dart:io';
import 'package:flutter_driver/flutter_driver.dart';

Future<Map<String, dynamic>> status(FlutterDriver driver) async =>
    jsonDecode(await driver.requestData('status', timeout: const Duration(seconds: 15))) as Map<String, dynamic>;

String hintFor(String key) {
  final config = jsonDecode(File('assets/esri_map_assets/mapConfig.json').readAsStringSync()) as Map<String, dynamic>;
  return (((config['layers'] as Map)[key] as Map)['hint'] as String).trim();
}

void checkHint(Map<String, dynamic> state, String key) {
  final expected = hintFor(key);
  check(state['snackbarText'] == expected, 'Wrong campus points hint for $key: ${state['snackbarText']}');
}

Future<Map<String, dynamic>> waitFor(
  FlutterDriver driver,
  bool Function(Map<String, dynamic>) predicate,
  String label,
) async {
  final deadline = DateTime.now().add(const Duration(seconds: 60));
  Map<String, dynamic>? last;
  while (DateTime.now().isBefore(deadline)) {
    last = await status(driver);
    if (last['fallback'] == true) throw StateError('Map entered fallback: $last');
    if (predicate(last)) return last;
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
  await screenshot(driver, 'failure-$label');
  throw StateError('Timed out waiting for $label: $last');
}

void check(bool condition, String message) {
  if (!condition) throw StateError(message);
}

void checkPins(Map<String, dynamic> state, String key, {bool requirePins = false}) {
  final counts = state['pointCounts'] as Map;
  check(counts.keys.every((value) => value == key), 'Unselected category rendered: $counts');
  if (requirePins) check((counts[key] as int? ?? 0) > 0, 'Selected category did not render: $state');
  check(counts.values.fold<int>(0, (sum, count) => sum + (count as int)) <= 250, 'Campus marker budget exceeded');
}

Future<void> screenshot(FlutterDriver driver, String name) async {
  final folder = Platform.environment['CAMPUS_POINTS_SCREENSHOTS'] ?? 'build/campus-points-native';
  await Directory(folder).create(recursive: true);
  final adb = adbExecutable;
  if (adb != null) {
    // Capture the native ArcGIS surface as well as Flutter's map controls.
    final device = Platform.environment['ESRI_SMOKE_DEVICE'] ?? 'emulator-5554';
    final capture = await Process.run(adb, ['-s', device, 'exec-out', 'screencap', '-p'], stdoutEncoding: null);
    check(capture.exitCode == 0, 'Native screenshot failed: ${capture.stderr}');
    await File('$folder/$name.png').writeAsBytes(capture.stdout as List<int>);
  } else {
    await File('$folder/$name.png').writeAsBytes(await driver.screenshot());
  }
}

Future<void> android(List<String> arguments) async {
  final adb = adbExecutable;
  if (adb == null) return;
  final device = Platform.environment['ESRI_SMOKE_DEVICE'] ?? 'emulator-5554';
  final result = await Process.run(adb, ['-s', device, 'shell', ...arguments]);
  if (result.exitCode != 0) throw StateError('Android lifecycle check failed: ${result.stderr}');
}

String? get adbExecutable {
  final configured = Platform.environment['ESRI_SMOKE_ADB'];
  if (configured != null) return configured;
  final sdk =
      Platform.environment['ANDROID_HOME'] ??
      Platform.environment['ANDROID_SDK_ROOT'] ??
      (Platform.isWindows && Platform.environment['LOCALAPPDATA'] != null
          ? '${Platform.environment['LOCALAPPDATA']}/Android/sdk'
          : null);
  if (sdk == null) return null;
  final executable = '$sdk/platform-tools/adb${Platform.isWindows ? '.exe' : ''}';
  return File(executable).existsSync() ? executable : null;
}

Future<Map<String, dynamic>> choose(FlutterDriver driver, String key) async {
  await driver.tap(find.byValueKey('campus_points_$key'));
  final hinted = await waitFor(driver, (s) => s['snackbarText'] == hintFor(key), 'hint for $key');
  checkHint(hinted, key);
  final state = await waitFor(driver, (s) => s['pointsSelected'] == key && s['pointsLoading'] == false, key);
  check(state['pointsPopup'] == true, 'Selecting a category closed its chooser');
  checkPins(state, key);
  return state;
}

Future<void> main() async {
  final driver = await FlutterDriver.connect();
  final unavailable = <String>[];
  try {
    await driver.runUnsynchronized(() async {
      await driver.setSemantics(true);
      if (adbExecutable != null) {
        for (final permission in ['POST_NOTIFICATIONS', 'ACCESS_COARSE_LOCATION', 'ACCESS_FINE_LOCATION']) {
          await android(['pm', 'grant', 'edu.ucsd', 'android.permission.$permission']);
        }
      }
      await driver.waitFor(find.byType('BottomTabBar'), timeout: const Duration(seconds: 60));
      await driver.requestData('map-tab');
      final initial = await waitFor(driver, (s) => s['ready'] == true, 'native map');
      final identity = initial['controllerIdentity'];
      final initialScale = (initial['scale'] as num).toDouble();
      if (initial['pointsControl'] == true) {
        await driver.tap(find.bySemanticsLabel('Map layers and displays'));
        await driver.tap(find.byValueKey('esri_campus_points_tile'));
        await driver.requestData('close-layers');
        await waitFor(driver, (s) => s['pointsControl'] == false, 'clean campus points state');
      }
      await driver.tap(find.bySemanticsLabel('Map layers and displays'));
      await driver.waitFor(find.byValueKey('esri_campus_points_tile'));
      await screenshot(driver, 'map-details');
      await driver.tap(find.byValueKey('esri_campus_points_tile'));
      final hinted = await waitFor(
        driver,
        (s) => s['snackbarText'] == hintFor('pointsOfInterest'),
        'default campus points hint',
      );
      checkHint(hinted, 'pointsOfInterest');
      final enabled = await waitFor(
        driver,
        (s) => s['pointsSelected'] == 'pointsOfInterest' && s['pointsLoading'] == false,
        'default campus category',
      );
      check(enabled['pointsControl'] == true, 'Enabling Campus Points did not reveal its control');
      checkPins(enabled, 'pointsOfInterest', requirePins: true);
      check(
        ((enabled['scale'] as num).toDouble() - initialScale).abs() < initialScale * 0.01,
        'Enabling points changed the camera',
      );
      await screenshot(driver, 'points-of-interest');

      for (final key in ['usefulPoints', 'academicPoints', 'studentResidentPoints']) {
        var state = await choose(driver, key);
        if (state['pointsError'] == true) {
          await driver.tap(find.text('Retry'));
          state = await waitFor(driver, (s) => s['pointsLoading'] == false, 'category retry');
          if (state['pointsError'] == true) unavailable.add(key);
        }
        checkPins(state, key);
        await screenshot(driver, key);
      }

      await choose(driver, 'pointsOfInterest');
      final displayed = await waitFor(
        driver,
        (s) => ((s['pointCounts'] as Map)['pointsOfInterest'] as int? ?? 0) > 0,
        'cached points of interest pins',
      );
      checkPins(displayed, 'pointsOfInterest', requirePins: true);

      await driver.tap(find.byTooltip('Close Campus Points'));
      await waitFor(driver, (s) => s['pointsPopup'] == false, 'closed campus points selector');
      await waitFor(driver, (s) => s['snackbarText'] == null, 'campus points hint dismissed');

      final chip = await waitFor(driver, (s) => s['pointsChipTappable'] == true, 'interactive campus points chip');
      check(chip['pointsLabel'] == 'Points of Interest', 'Campus points chip did not identify the active category');
      await driver.tap(find.byValueKey('esri_campus_points_chip'));
      await waitFor(driver, (s) => s['poiListOpen'] == true, 'campus points list from chip');
      final stacking = jsonDecode(await driver.requestData('check-left-fab-stacking')) as Map<String, dynamic>;
      check(
        stacking['leftFabStackingTested'] == true &&
            stacking['leftFabCoveredByPoiList'] == true &&
            stacking['leftFabTapHitsPoiList'] == true &&
            stacking['leftFabTapHitsLeftFab'] == false,
        'Left FAB stacked above the campus points list: $stacking',
      );
      await screenshot(driver, 'campus-points-list');
      await driver.requestData('close-poi-list');
      await waitFor(driver, (s) => s['poiListOpen'] == false, 'closed campus points list');

      print('CAMPUS_POINTS_STEP pin_without_transit');
      check((await status(driver))['transitControl'] == false, 'Early pin check must run without Transit');
      await driver.requestData('tap-campus-pin');
      final campusDetail = await waitFor(driver, (s) => s['detailName'] != null, 'campus details without Transit');
      check(campusDetail['calloutName'] == campusDetail['detailName'], 'Campus callout and detail disagree');
      await Future<void>.delayed(const Duration(seconds: 3));
      await screenshot(driver, 'campus-detail-without-transit');
      await driver.requestData('close-detail');
      await waitFor(
        driver,
        (s) => s['poiListOpen'] == true && s['categoryListLabel'] == 'Points of Interest',
        'campus category after details',
      );
      await driver.requestData('close-poi-list');
      print('CAMPUS_POINTS_STEP pin_without_transit_passed');
      await driver.tap(find.bySemanticsLabel('Map layers and displays'));
      await driver.tap(find.bySemanticsLabel('Transit'));
      await driver.requestData('close-layers');
      await waitFor(driver, (s) => s['transitControl'] == true, 'Transit layer');
      await driver.tap(find.bySemanticsLabel('Transit routes'));
      await waitFor(driver, (s) => s['transitPopup'] == true && s['transitLegendRendered'] == true, 'Transit chooser');
      await driver.tap(find.byValueKey('esri_campus_points_fab'));
      final together = await waitFor(
        driver,
        (s) => s['pointsPopup'] == true && s['transitPopup'] == false,
        'independent selectors',
      );
      check(together['transitControl'] == true, 'Opening Campus Points disabled Transit');
      print('CAMPUS_POINTS_TRANSIT ${jsonEncode((together['mapDiagnostics'] as Map)['featureLayers'])}');
      checkPins(together, 'pointsOfInterest', requirePins: true);
      await screenshot(driver, 'campus-points-with-transit');

      await driver.tap(find.byTooltip('Close Campus Points'));
      print('CAMPUS_POINTS_STEP pin_with_transit');
      await driver.requestData('tap-campus-pin');
      final selected = await waitFor(driver, (s) => s['detailName'] != null, 'campus point details');
      check(selected['calloutName'] == selected['detailName'], 'Campus callout and details identify different points');
      await screenshot(driver, 'campus-point-detail');
      await driver.requestData('close-detail');
      await waitFor(
        driver,
        (s) => s['detailName'] == null && s['poiListOpen'] == true && s['categoryListLabel'] == 'Points of Interest',
        'correct category after detail close',
      );
      await driver.requestData('close-poi-list');

      await driver.tap(find.byType('TextField'));
      await driver.enterText('Geisel');
      await driver.requestData('submit-search');
      final suppressed = await waitFor(
        driver,
        (s) => s['pointsControl'] == true && (s['pointCounts'] as Map).isEmpty,
        'search suppressed campus pins',
      );
      check(suppressed['pointsControl'] == true, 'Search did not suppress campus pins');
      await driver.requestData('clear-search');
      final restored = await waitFor(
        driver,
        (s) => s['pointsControl'] == true && ((s['pointCounts'] as Map)['pointsOfInterest'] as int? ?? 0) > 0,
        'campus pins after clearing search',
      );
      checkPins(restored, 'pointsOfInterest', requirePins: true);

      // A local lecture hall also exists in the Academic cache. A normal search
      // selection must retain its own detail/callout and never reopen that layer.
      await driver.tap(find.byType('TextField'));
      await driver.enterText('Applied Physics and Mathematics');
      await driver.requestData('submit-search');
      await waitFor(driver, (s) => (s['searchPinCount'] as int) > 0, 'local lecture hall search');
      await driver.requestData('tap-map-pin');
      final generalDetail = await waitFor(
        driver,
        (s) => s['detailName'] != null && s['calloutName'] == s['detailName'],
        'normal search detail',
      );
      await driver.requestData('home-tab');
      await driver.requestData('map-tab');
      await waitFor(
        driver,
        (s) => s['ready'] == true && s['calloutName'] == generalDetail['detailName'],
        'normal callout after tab switch',
      );
      await screenshot(driver, 'general-search-detail');
      await driver.requestData('close-detail');
      await driver.requestData('clear-search');
      await waitFor(
        driver,
        (s) => s['pointsLabel'] == 'Points of Interest',
        'unchanged campus category after normal details',
      );

      await driver.requestData('home-tab');
      await driver.requestData('map-tab');
      var returned = await waitFor(
        driver,
        (s) => s['ready'] == true && s['pointsControl'] == true,
        'retained campus controls',
      );
      check(returned['controllerIdentity'] == identity, 'Tab switch recreated the native map');
      await driver.tap(find.byValueKey('esri_campus_points_fab'));
      returned = await waitFor(driver, (s) => s['pointsSelected'] == 'pointsOfInterest', 'restored selection');
      check(
        returned['pointsSelected'] == 'pointsOfInterest' && returned['pointsLabel'] == 'Points of Interest',
        'Tab switch lost the campus points selection',
      );
      await driver.tap(find.byTooltip('Close Campus Points'));

      if (adbExecutable != null) {
        await android(['input', 'keyevent', 'KEYCODE_HOME']);
        await Future<void>.delayed(const Duration(seconds: 1));
        await android(['am', 'start', '-n', 'edu.ucsd/.MainActivity']);
        returned = await waitFor(driver, (s) => s['ready'] == true && s['pointsControl'] == true, 'background resume');
        check(
          returned['controllerIdentity'] == identity && returned['pointsLabel'] == 'Points of Interest',
          'Backgrounding lost map or campus category state',
        );
      }

      await driver.tap(find.bySemanticsLabel('Map layers and displays'));
      await driver.tap(find.byValueKey('esri_campus_points_tile'));
      await driver.requestData('close-layers');
      final off = await status(driver);
      check(
        off['pointsControl'] == false && (off['pointCounts'] as Map).isEmpty,
        'Disabling Campus Points left its control or pins',
      );
      await driver.tap(find.bySemanticsLabel('Map layers and displays'));
      await driver.tap(find.byValueKey('esri_campus_points_tile'));
      final back = await waitFor(
        driver,
        (s) => s['pointsSelected'] == 'pointsOfInterest' && s['pointsLoading'] == false,
        'remembered enabled category',
      );
      checkPins(back, 'pointsOfInterest', requirePins: true);
      await screenshot(driver, 'campus-points-final');
      print(
        'CAMPUS_POINTS_SMOKE_RESULT ${jsonEncode({'nativeReady': true, 'singleCategory': true, 'hints': true, 'chipList': true, 'leftFabStacking': true, 'suppression': true, 'transit': true, 'pinDetails': true, 'search': true, 'retainedMap': true, 'backendUnavailable': unavailable})}',
      );
    });
  } finally {
    await driver.close();
  }
}
