import 'dart:convert';
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_basemaps.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_config.dart';
import 'package:campus_mobile_experimental/core/services/esri_map_services/esrimap_basemap_factory.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('EsriMapConfig & Vector Basemaps', () {
    test('vector styles use portal resources without item data or the service default style', () {
      for (final portal in ['https://www.arcgis.com', 'https://admin-enterprise-gis.ucsd.edu/portal/']) {
        final uri = vectorTileStyleUri(portal, 'campus-item');
        expect(uri.path, endsWith('/sharing/rest/content/items/campus-item/resources/styles/root.json'));
        expect(uri.path, isNot(contains('//')));
        expect(uri.host, Uri.parse(portal).host);
        expect(uri.queryParameters, {'f': 'json'});
      }
    });

    test('mapConfig.json parses Living Atlas and UCSD vector tile basemap configurations correctly', () async {
      final configString = await rootBundle.loadString('assets/esri_map_assets/mapConfig.json');
      final jsonMap = jsonDecode(configString) as Map<String, dynamic>;
      final config = EsriMapConfig.fromJson(jsonMap);

      // Default remains colored when the campus service is unavailable.
      final defaultBasemap = config.basemaps['defaultMap'];
      expect(defaultBasemap, isNotNull);
      expect(defaultBasemap!.baseLayers.length, 2);
      expect(defaultBasemap.baseLayers.any((l) => l.itemId == defaultBasemapBackgroundItemId), isTrue);
      expect(defaultBasemap.baseLayers.any((l) => l.itemId == 'e19f33d2c1f44967aef673306c483913'), isTrue);
      expect(campusBasemapLayerSpecs(BasemapType.defaultMap, config).map((layer) => layer.itemId), [
        'e19f33d2c1f44967aef673306c483913',
      ]);

      expect(config.basemaps.keys, ['defaultMap', 'satellite', 'dark', 'blueprint']);

      // Verify Dark basemap includes Living Atlas Dark Gray vector base and UCSD campus vector tile
      final darkBasemap = config.basemaps['dark'];
      expect(darkBasemap, isNotNull);
      expect(darkBasemap!.baseLayers.length, 2);
      expect(darkBasemap.baseLayers.any((l) => l.itemId == '5e9b3685f4c24d8781073dd928ebda50'), isTrue);
      expect(darkBasemap.baseLayers.any((l) => l.itemId == '09d7b3934b6c4c2cad8380c04e08c1b1'), isTrue);

      // Verify Satellite basemap uses worldImagery
      final satelliteBasemap = config.basemaps['satellite'];
      expect(satelliteBasemap, isNotNull);
      expect(satelliteBasemap!.baseLayers.any((l) => l.serviceKey == 'worldImagery'), isTrue);

      // Verify Blueprint basemap is registered with no config base layers
      // (its tiles come from the ArcGIS BasemapStyle service instead).
      final blueprintBasemap = config.basemaps['blueprint'];
      expect(blueprintBasemap, isNotNull);
      expect(blueprintBasemap!.label, 'Blueprint');
      expect(blueprintBasemap.baseLayers, isEmpty);
      expect(blueprintBasemap.thumbnailAsset, 'assets/esri_map_assets/blueprint_thumbnail.png');
    });

    test('a legacy white background never overlays Default as campus detail', () async {
      final jsonMap =
          jsonDecode(await rootBundle.loadString('assets/esri_map_assets/mapConfig.json')) as Map<String, dynamic>;
      final baseLayers = jsonMap['basemaps']['defaultMap']['baseLayers'] as List;
      baseLayers.first['itemId'] = '291da5eab3a0412593b66d384379f89f';
      baseLayers.add({'type': 'arcgisVectorTiled', 'itemId': darkBasemapBackgroundItemId});
      final config = EsriMapConfig.fromJson(jsonMap);

      expect(campusBasemapLayerSpecs(BasemapType.defaultMap, config).map((layer) => layer.itemId), [
        'e19f33d2c1f44967aef673306c483913',
      ]);
      expect(campusBasemapLayerSpecs(BasemapType.dark, config).map((layer) => layer.itemId), [
        '09d7b3934b6c4c2cad8380c04e08c1b1',
      ]);
    });

    test('basemapKey and basemapTypeFromKey mapping', () {
      expect(basemapKey(BasemapType.defaultMap), 'defaultMap');
      expect(basemapKey(BasemapType.dark), 'dark');
      expect(basemapKey(BasemapType.blueprint), 'blueprint');
      expect(basemapKey(BasemapType.satellite), 'satellite');

      expect(basemapTypeFromKey('defaultMap'), BasemapType.defaultMap);
      expect(basemapTypeFromKey('light'), isNull);
      expect(basemapTypeFromKey('dark'), BasemapType.dark);
      expect(basemapTypeFromKey('blueprint'), BasemapType.blueprint);
      expect(basemapTypeFromKey('satellite'), BasemapType.satellite);
    });
  });
}
