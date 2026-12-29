import 'dart:convert';
import 'dart:io';
import 'package:flutter_driver/flutter_driver.dart';
import 'esri_campus_points_smoke_test.dart' as smoke;

Future<Map<String, dynamic>> waitForBasemap(FlutterDriver driver, String itemId) => smoke.waitFor(driver, (state) {
  if (state['ready'] != true) return false;
  final bases = (state['mapDiagnostics'] as Map)['baseLoads'] as List;
  return bases.isNotEmpty && (bases.first['uri'] as String? ?? '').contains(itemId);
}, 'basemap $itemId');

void checkNoWhiteOverlay(Map<String, dynamic> state) {
  final bases = (state['mapDiagnostics'] as Map)['baseLoads'] as List;
  smoke.check(
    bases.every((base) => !(base['uri'] as String? ?? '').contains('291da5eab3a0412593b66d384379f89f')),
    'The legacy white canvas was added over Default',
  );
}

Future<bool> verifyAutomaticRecovery(FlutterDriver driver) async {
  final adb = smoke.adbExecutable!;
  final device = Platform.environment['ESRI_SMOKE_DEVICE'] ?? 'emulator-5554';
  final pid = (await Process.run(adb, ['-s', device, 'shell', 'pidof', 'edu.ucsd'])).stdout.toString().trim();
  final deadline = DateTime.now().add(const Duration(seconds: 45));
  while (DateTime.now().isBefore(deadline)) {
    final state = await smoke.status(driver);
    final bases = (state['mapDiagnostics'] as Map)['baseLoads'] as List;
    final campusRendered = bases.any(
      (base) =>
          (base['uri'] as String? ?? '').contains('e19f33d2c1f44967aef673306c483913') &&
          (base['view'] as List? ?? []).contains('active') &&
          !(base['view'] as List? ?? []).contains('error') &&
          base['error'] == null,
    );
    if (campusRendered) return true;
    final log = await Process.run(adb, ['-s', device, 'logcat', '-d', '--pid=$pid', '-s', 'flutter']);
    final failures = RegExp('Campus map details unavailable').allMatches(log.stdout.toString()).length;
    if (failures >= 2) return false;
    await Future<void>.delayed(const Duration(seconds: 2));
  }
  throw StateError('Default neither rendered nor retried automatically');
}

Future<void> main() async {
  final driver = await FlutterDriver.connect();
  try {
    await driver.runUnsynchronized(() async {
      await driver.setSemantics(true);
      for (final permission in ['POST_NOTIFICATIONS', 'ACCESS_COARSE_LOCATION', 'ACCESS_FINE_LOCATION']) {
        await smoke.android(['pm', 'grant', 'edu.ucsd', 'android.permission.$permission']);
      }
      await driver.waitFor(find.byType('BottomTabBar'), timeout: const Duration(seconds: 60));
      await driver.requestData('map-tab');
      final initial = await waitForBasemap(driver, 'de26a3cf4cc9451298ea173c4b324736');
      checkNoWhiteOverlay(initial);
      await smoke.screenshot(driver, 'default-first-open');
      // No map-type actions occur before this check: recovery is autonomous.
      final campusRendered = await verifyAutomaticRecovery(driver);
      final autoState = await waitForBasemap(driver, 'de26a3cf4cc9451298ea173c4b324736');
      smoke.check(autoState['controllerIdentity'] == initial['controllerIdentity'], 'Recovery recreated the map');
      smoke.check(
        ((autoState['scale'] as num) - (initial['scale'] as num)).abs() < (initial['scale'] as num) * 0.01,
        'Recovery moved the camera',
      );

      for (final entry in {
        'Dark': '5e9b3685f4c24d8781073dd928ebda50',
        'Default': 'de26a3cf4cc9451298ea173c4b324736',
      }.entries) {
        await driver.tap(find.bySemanticsLabel('Map layers and displays'));
        await driver.tap(find.bySemanticsLabel(entry.key));
        await driver.requestData('close-layers');
        final state = await waitForBasemap(driver, entry.value);
        if (entry.key == 'Default') checkNoWhiteOverlay(state);
      }

      await driver.requestData('home-tab');
      await driver.requestData('map-tab');
      final returned = await waitForBasemap(driver, 'de26a3cf4cc9451298ea173c4b324736');
      checkNoWhiteOverlay(returned);
      smoke.check(returned['controllerIdentity'] == initial['controllerIdentity'], 'Tab switch recreated the map');
      await smoke.screenshot(driver, 'default-after-reopen');
      print(
        'DEFAULT_STARTUP_RESULT ${jsonEncode({'firstOpen': true, 'automaticRetry': true, 'campusRendered': campusRendered, 'dark': true, 'reselect': true, 'tabRetention': true})}',
      );
    });
  } finally {
    await driver.close();
  }
}
