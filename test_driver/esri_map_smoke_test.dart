import 'dart:convert';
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

Future<void> main() async {
  final driver = await FlutterDriver.connect();
  try {
    await driver.runUnsynchronized(() async {
      await driver.waitFor(find.byType('BottomTabBar'), timeout: const Duration(seconds: 60));
      if ((await _status(driver))['maps'] != 0) throw StateError('Home mounted a native map before its first visit');
      double? expectedScale;
      for (var visit = 0; visit < 5; visit++) {
        await driver.tap(find.text('MAP'));
        final status = await _waitForMap(driver);
        if (status['fallback'] == true) {
          await driver.waitFor(find.text('Search campus locations'));
          print('SMOKE_RESULT ${jsonEncode({'nativeReady': false, 'fallbackShown': true, 'completedVisits': visit})}');
          return;
        }
        if (status['maps'] != 1) throw StateError('More than one native map was mounted');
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
        await driver.tap(find.text('HOME'));
        await driver.waitForAbsent(find.byType('ArcGISMapView'), timeout: const Duration(seconds: 15));
        if ((await _status(driver))['maps'] != 0) throw StateError('Hidden tab retained its native view');
        print('SMOKE_PHASE hidden visit=${visit + 1}');
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      print(
        'SMOKE_RESULT ${jsonEncode({'nativeReady': true, 'completedVisits': 5, 'panZoom': true, 'hiddenMapWidgetsRemoved': true})}',
      );
    });
  } finally {
    await driver.close();
  }
}
