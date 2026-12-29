import 'dart:convert';
import 'dart:io';

import 'package:campus_mobile_experimental/core/utils/esri_transit_symbols.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('all six portal routes keep their stroke colors, widths and classifier values', () {
    final renderer =
        jsonDecode(File('test/fixtures/esri_transit_route_renderer.json').readAsStringSync()) as Map<String, dynamic>;
    final original = jsonEncode(renderer);
    final result = simplifyTransitRenderer(renderer);
    final routes = result['uniqueValueInfos'] as List;
    final expected = {
      'GC - Grocery Shuttle Convoy': [192, 147, 56, 255],
      'IL - Inside Loop': [255, 205, 0, 255],
      'ML - Mesa Loop': [252, 137, 0, 255],
      'OL - Outside Loop': [32, 24, 61, 196],
      "R - Regent's Express": [110, 150, 59, 255],
      'SIO - Scripps Institute of Oceanography': [144, 167, 211, 255],
    };
    expect(routes, hasLength(6));
    expect(result['field1'], 'shape_id');
    for (var index = 0; index < routes.length; index++) {
      final route = routes[index];
      expect(route['symbol']['type'], 'esriSLS');
      expect(route['symbol']['color'], expected[route['label']]);
      expect(route['symbol']['width'], route['label'] == "R - Regent's Express" ? 4.447 : 3.697);
      expect(route['value'], renderer['uniqueValueInfos'][index]['value']);
      expect(result['uniqueValueGroups'][0]['classes'][index]['symbol']['color'], expected[route['label']]);
    }
    expect(jsonEncode(result), isNot(contains('CIM')));
    expect(jsonEncode(renderer), original);
  });

  test('shuttle markers use the colored fill instead of a black outline or white center', () {
    final result = simplifyTransitRenderer({
      'type': 'simple',
      'symbol': {
        'type': 'CIMSymbolReference',
        'symbol': {
          'type': 'CIMPointSymbol',
          'symbolLayers': [
            {
              'type': 'CIMVectorMarker',
              'size': 18.75,
              'markerGraphics': [
                {
                  'symbol': {
                    'symbolLayers': [
                      {
                        'type': 'CIMSolidStroke',
                        'color': [0, 0, 0, 255],
                      },
                      {
                        'type': 'CIMSolidFill',
                        'color': [110, 150, 59, 255],
                      },
                    ],
                  },
                },
              ],
            },
            {
              'type': 'CIMVectorMarker',
              'size': 12.5,
              'markerGraphics': [
                {
                  'symbol': {
                    'symbolLayers': [
                      {
                        'type': 'CIMSolidFill',
                        'color': [255, 255, 255, 255],
                      },
                    ],
                  },
                },
              ],
            },
          ],
        },
      },
    });
    expect(result['symbol']['type'], 'esriSMS');
    expect(result['symbol']['color'], [110, 150, 59, 255]);
    expect(result['symbol']['size'], 18.75);
  });

  test('existing simple symbols and renderer options are preserved', () {
    final renderer = {
      'type': 'simple',
      'symbol': {
        'type': 'esriSLS',
        'style': 'esriSLSDash',
        'color': [0, 98, 155, 255],
        'width': 3,
      },
      'visualVariables': [
        {'type': 'rotationInfo', 'field': 'bearing'},
      ],
    };
    expect(simplifyTransitRenderer(renderer), renderer);
  });
}
