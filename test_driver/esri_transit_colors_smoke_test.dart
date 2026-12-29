import 'package:flutter_driver/flutter_driver.dart';
import 'esri_campus_points_smoke_test.dart' as smoke;

Future<void> main() async {
  final driver = await FlutterDriver.connect();
  try {
    await driver.runUnsynchronized(() async {
      await driver.setSemantics(true);
      await driver.waitFor(find.byType('BottomTabBar'), timeout: const Duration(seconds: 60));
      await driver.requestData('map-tab');
      var state = await smoke.waitFor(driver, (s) => s['ready'] == true, 'native map');
      if (state['transitControl'] != true) {
        await driver.tap(find.bySemanticsLabel('Map layers and displays'));
        await driver.tap(find.bySemanticsLabel('Transit'));
        await driver.requestData('close-layers');
      }
      await smoke.waitFor(driver, (s) => s['transitControl'] == true, 'Transit layer');
      state = await smoke.status(driver);
      if (state['transitPopup'] != true) await driver.tap(find.bySemanticsLabel('Transit routes'));
      state = await smoke.waitFor(driver, (s) => s['transitLegendRendered'] == true, 'colored Transit legend');
      final layers = (state['mapDiagnostics'] as Map)['featureLayers'] as List;
      final lineLayer = layers.firstWhere((layer) => (layer['name'] as String).contains('Route Lines')) as Map;
      final renderer = lineLayer['rendererJson'] as Map;
      smoke.check(renderer['field1'] == 'shape_id', 'Route classifier was changed');
      final routes = renderer['uniqueValueInfos'] as List;
      final colors = {
        'GC - Grocery Shuttle Convoy': [192, 147, 56, 255],
        'IL - Inside Loop': [255, 205, 0, 255],
        'ML - Mesa Loop': [252, 137, 0, 255],
        'OL - Outside Loop': [32, 24, 61, 196],
        "R - Regent's Express": [110, 150, 59, 255],
        'SIO - Scripps Institution of Oceanography': [144, 167, 211, 255],
      };
      smoke.check(routes.length == colors.length, 'Missing transit routes');
      for (final route in routes) {
        final symbol = route['symbol'] as Map;
        smoke.check(symbol['type'] == 'esriSLS', 'Advanced route symbol reached native rendering');
        smoke.check(
          symbol['color'].toString() == colors[route['label']].toString(),
          'Wrong color for ${route['label']}: $symbol',
        );
        if (route['label'] == 'ML - Mesa Loop') {
          smoke.check(route['value'] == 'Mesa Loop', 'Mesa Loop classifier does not match the live feature data');
        }
      }
      for (final label in colors.keys) {
        await driver.tap(find.text(label));
        final hiddenState = await smoke.status(driver);
        final hiddenLayers = (hiddenState['mapDiagnostics'] as Map)['featureLayers'] as List;
        final hiddenLine = hiddenLayers.firstWhere((layer) => (layer['name'] as String).contains('Route Lines')) as Map;
        final route = routes.firstWhere((route) => route['label'] == label) as Map;
        final filter = hiddenLine['definitionExpression'] as String;
        smoke.check(
          filter.isNotEmpty && !filter.contains("'${route['value']}'"),
          'Hiding $label did not filter its route',
        );
        await driver.tap(find.text(label));
      }
      await Future<void>.delayed(const Duration(seconds: 3));
      state = await smoke.waitFor(driver, (state) {
        final layers = (state['mapDiagnostics'] as Map)['featureLayers'] as List;
        final line = layers.firstWhere((layer) => (layer['name'] as String).contains('Route Lines')) as Map;
        return (line['viewStatus'] as List?)?.contains('active') == true;
      }, 'transit lines drawn on map');
      smoke.check(state['ready'] == true && state['transitLegendRendered'] == true, 'Route toggles disrupted the map');
      await smoke.screenshot(driver, 'transit-restored-colors');
      print(
        'TRANSIT_COLORS_PASSED: six native route colors, live feature IDs, legend, toggles and active map rendering',
      );
    });
  } finally {
    await driver.close();
  }
}
