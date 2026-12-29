import 'dart:convert';
import 'dart:io';
import 'package:flutter_driver/flutter_driver.dart';

Future<Map<String, dynamic>> _status(FlutterDriver driver) async =>
    jsonDecode(await driver.requestData('status', timeout: const Duration(seconds: 15))) as Map<String, dynamic>;

Future<Map<String, dynamic>> _waitForMap(FlutterDriver driver) async {
  final deadline = DateTime.now().add(const Duration(seconds: 60));
  while (DateTime.now().isBefore(deadline)) {
    final status = await _status(driver);
    if (status['ready'] == true || status['fallback'] == true) return status;
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
  throw StateError('Native map readiness timed out');
}

/// Set ESRI_SMOKE_ADB and ESRI_SMOKE_DEVICE to exercise real Android lifecycle events.
Future<void> _androidCommand(List<String> arguments) async {
  final executable = Platform.environment['ESRI_SMOKE_ADB'];
  if (executable == null) throw StateError('ESRI_SMOKE_ADB is required for Android lifecycle checks');
  final device = Platform.environment['ESRI_SMOKE_DEVICE'];
  final result = await Process.run(executable, [
    if (device != null) ...['-s', device],
    'shell',
    ...arguments,
  ]);
  if (result.exitCode != 0) throw StateError('Android lifecycle command failed: ${result.stderr}');
}

Future<void> main() async {
  final driver = await FlutterDriver.connect();
  try {
    if (Platform.environment['ESRI_SMOKE_ADB'] != null) {
      // flutter drive may reinstall the app, clearing previously granted permissions.
      for (final permission in ['POST_NOTIFICATIONS', 'ACCESS_FINE_LOCATION', 'ACCESS_COARSE_LOCATION']) {
        await _androidCommand(['pm', 'grant', 'edu.ucsd', 'android.permission.$permission']);
      }
    }
    await driver.runUnsynchronized(() async {
      await driver.waitFor(find.byType('BottomTabBar'), timeout: const Duration(seconds: 60));
      if ((await _status(driver))['maps'] != 0) throw StateError('Home mounted a native map before its first visit');
      double? expectedScale;
      int? controllerIdentity;
      for (var visit = 0; visit < 5; visit++) {
        await driver.requestData('map-tab');
        final status = await _waitForMap(driver);
        if (status['fallback'] == true) {
          throw StateError('The map showed its failure screen on visit ${visit + 1}');
        }
        if (status['maps'] != 1) throw StateError('More than one native map was mounted');
        controllerIdentity ??= status['controllerIdentity'] as int;
        if (status['controllerIdentity'] != controllerIdentity) throw StateError('The map controller was recreated');
        if (expectedScale != null) {
          final scale = (status['scale'] as num?)?.toDouble();
          if (scale == null || (scale - expectedScale).abs() > expectedScale * 0.05) {
            throw StateError('Reopening the map did not preserve its scale');
          }
        }
        print('SMOKE_PHASE visible visit=${visit + 1}');
        await Future<void>.delayed(const Duration(seconds: 1));
        await driver.scroll(find.byType('ArcGISMapView'), -100, 30, const Duration(milliseconds: 500));
        await driver.requestData('zoom', timeout: const Duration(seconds: 15));
        if ((await _waitForMap(driver))['ready'] != true) throw StateError('Map failed during pan/zoom');
        await Future<void>.delayed(const Duration(milliseconds: 300));
        expectedScale = ((await _status(driver))['scale'] as num).toDouble();
        if (Platform.environment['ESRI_SMOKE_ADB'] != null) {
          await _androidCommand(['cmd', 'statusbar', 'expand-notifications']);
          await Future<void>.delayed(const Duration(seconds: 1));
          await _androidCommand(['cmd', 'statusbar', 'collapse']);
          if ((await _waitForMap(driver))['controllerIdentity'] != controllerIdentity) {
            throw StateError('Notification shade recreated the map');
          }
          await _androidCommand(['input', 'keyevent', 'KEYCODE_HOME']);
          await Future<void>.delayed(const Duration(seconds: 1));
          await _androidCommand(['am', 'start', '-n', 'edu.ucsd/.MainActivity']);
          final resumed = await _waitForMap(driver);
          if (resumed['ready'] != true || resumed['controllerIdentity'] != controllerIdentity) {
            throw StateError('Backgrounding interrupted the map');
          }
          final resumedScale = (resumed['scale'] as num?)?.toDouble();
          if (resumedScale == null || (resumedScale - expectedScale).abs() > expectedScale * 0.05) {
            throw StateError('Backgrounding changed the camera');
          }
        }
        await driver.requestData('home-tab');
        final hidden = await _status(driver);
        if (hidden['maps'] != 1 || hidden['controllerIdentity'] != controllerIdentity) {
          throw StateError('Tab switch discarded the native map');
        }
        print('SMOKE_PHASE hidden visit=${visit + 1}');
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      print(
        'SMOKE_RESULT ${jsonEncode({'nativeReady': true, 'completedVisits': 5, 'panZoom': true, 'retainedMap': true, 'androidLifecycle': Platform.environment['ESRI_SMOKE_ADB'] != null})}',
      );
    });
  } finally {
    await driver.close();
  }
}
