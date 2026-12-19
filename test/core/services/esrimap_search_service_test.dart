import 'dart:convert';

import 'package:campus_mobile_experimental/core/models/esri_map_models/map_search_result.dart';
import 'package:campus_mobile_experimental/core/services/esri_map_services/esrimap_search_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const localRecreationNames = [
    'Triton Bar Park',
    'Muir Tennis Courts',
    'John Muir Field',
    'Sixth West Lawn',
    'Marshall Field',
    'UCSD North Court',
    'La Jolla Trail',
    'Torrey Pines Gliderport',
    'UCSD Rec Coast Tennis Court',
    'Warren Tennis Courts',
    'Warren Volleyball Courts',
    'Challenge Course',
    'Torrey Pines City Beach',
  ];

  MapSearchResult poi(String name, String subtitle, {double latitude = 32.88, double longitude = -117.23}) =>
      MapSearchResult(
        name: name,
        subtitle: subtitle,
        latitude: latitude,
        longitude: longitude,
        source: MapSearchSource.poi,
      );

  test('mergeFoodResults keeps curated dining results and scoped supplemental legs', () {
    final merged = EsriMapSearchService.mergeFoodResults(
      diningAndBeverage: [
        poi('Blue Pepper Asian Cuisine', 'Dining and Beverage - Cafes and Restaurants'),
        poi('Canyon Vista Marketplace', 'Dining and Beverage - Cafes and Restaurants'),
      ],
      diningBuildings: [
        MapSearchResult(
          name: 'Canyon Vista',
          subtitle: 'Canyon Vista Administrative and Dining Facility',
          latitude: 32.884,
          longitude: -117.233,
          source: MapSearchSource.building,
        ),
      ],
      vendingMachines: [poi('Vending Machine', 'Services - Vending Machines')],
      markets: [
        poi('Sunshine Market', 'Shopping - Markets'),
        poi('Park & Market Future Chargers', 'Mobility - Electric Vehicle Charging'),
        poi('Hydration Location - Rogers Market', 'Services - Hydration'),
      ],
      foodPantries: [
        poi('Triton Food Pantry', 'Sustainability - Sustainability'),
        poi('Student Center Garden', 'Sustainability - Gardens'),
      ],
    );

    expect(merged.map((r) => r.name), [
      'Blue Pepper Asian Cuisine',
      'Canyon Vista Marketplace',
      'Canyon Vista',
      'Vending Machine',
      'Sunshine Market',
      'Triton Food Pantry',
    ]);
  });

  test('mergeFoodResults deduplicates exact duplicates while keeping same-named locations', () {
    final merged = EsriMapSearchService.mergeFoodResults(
      diningAndBeverage: [
        poi('The Food Co-op', 'Dining and Beverage - Cafes and Restaurants'),
        poi('The Food Co-op', 'Dining and Beverage - Cafes and Restaurants', longitude: -117.24),
        poi('The Food Co-op', 'Dining and Beverage - Cafes and Restaurants'),
      ],
      diningBuildings: const [],
      vendingMachines: const [],
      markets: const [],
    );

    expect(merged, hasLength(2));
    expect(merged.map((r) => r.longitude), [-117.23, -117.24]);
  });

  for (final exceptionFails in [false, true]) {
    test('fetchFoodResults handles 64 Degrees with exception failure: $exceptionFails', () async {
      await http.runWithClient(
        () async {
          final results = await EsriMapSearchService.fetchFoodResults();
          expect(
            results.map((r) => r.name),
            exceptionFails ? ['OceanView Terrace'] : ['OceanView Terrace', '64 Degrees'],
          );
        },
        () => MockClient((request) async {
          final query = request.url.queryParameters['q'];
          if (query == '64 Degrees' && exceptionFails) return http.Response('Unavailable', 503);
          final results = request.url.path.endsWith('/buildings')
              ? query == 'dining'
                    ? [
                        {
                          'name': 'OceanView Terrace',
                          'subtitle': 'OceanView Terrace | OceanView | Marshall College Dining',
                          'latitude': 32.88314273,
                          'longitude': -117.24268961,
                        },
                      ]
                    : query == '64 Degrees'
                    ? [
                        {
                          'name': '64 Degrees',
                          'subtitle':
                              '64 Degrees | Plaza Cafe | Revelle College Commons | Revelle Commons | Revelle Plaza Cafe',
                          'latitude': 32.87468291,
                          'longitude': -117.24228591,
                        },
                        {
                          'name': '64 Degrees Annex',
                          'subtitle': 'Administrative Offices',
                          'latitude': 32.874,
                          'longitude': -117.242,
                        },
                      ]
                    : []
              : [];
          return http.Response(jsonEncode({'results': results}), 200);
        }),
      );
    });
  }

  test(
    'fetchFoodResults throws when every request fails',
    () => http.runWithClient(
      () => expectLater(EsriMapSearchService.fetchFoodResults(), throwsException),
      () => MockClient((request) async => http.Response('Unavailable', 503)),
    ),
  );

  for (final otherRequestsFail in [false, true]) {
    test(
      'fetchFoodResults accepts empty success with other requests failing: $otherRequestsFail',
      () => http.runWithClient(
        () => expectLater(EsriMapSearchService.fetchFoodResults(), completion(isEmpty)),
        () => MockClient(
          (request) async => !otherRequestsFail || request.url.queryParameters.containsKey('class')
              ? http.Response('{"results":[]}', 200)
              : http.Response('Unavailable', 503),
        ),
      ),
    );
  }

  test(
    'fetchFoodResults preserves results from the only successful request',
    () => http.runWithClient(
      () async {
        final results = await EsriMapSearchService.fetchFoodResults();
        expect(results.map((r) => r.name), ['Triton Food Pantry']);
      },
      () => MockClient(
        (request) async => request.url.queryParameters['q'] == 'pantry'
            ? http.Response(
                jsonEncode({
                  'results': [poi('Triton Food Pantry', 'Sustainability - Sustainability').toJson()],
                }),
                200,
              )
            : http.Response('Unavailable', 503),
      ),
    ),
  );

  test('fetchRecreationResults keeps curated, trailhead, and athletic rows and drops non-exact matches', () {
    Map<String, dynamic> row(String name, double lat) => {'name': name, 'latitude': lat, 'longitude': -117.23};
    return http.runWithClient(
      () async {
        final results = await EsriMapSearchService.fetchRecreationResults();
        expect(
          results.map((r) => r.name),
          unorderedEquals([
            'TEC Cafe',
            'RIMAC',
            'RIMAC Field',
            'Warren Field House',
            'Epstein Family Amphitheater',
            'Sun God, 1983',
            'Triton Track',
            'Sun God Stroll Trailhead',
            'Birch Aquarium at Scripps',
            ...localRecreationNames,
          ]),
        );
      },
      () => MockClient((request) async {
        final params = request.url.queryParameters;
        final isBuildings = request.url.path.endsWith('/buildings');
        final results = switch ((isBuildings, params['class'], params['q'])) {
          (false, 'Recreation Facilities', _) => [row('Sun God Stroll Trailhead', 32.1)],
          (false, 'Athletic Facilities', _) => [row('Triton Track', 32.2)],
          (false, _, 'TEC Cafe') => [row('TEC Cafe', 32.3), row('TEC Cafe Annex Hydration', 32.4)],
          (true, _, 'RIMAC') => [row('RIMAC', 32.5), row('North Campus Restrooms Building', 32.6)],
          (false, _, 'RIMAC Field') => [row('RIMAC Field', 32.887203), row('M018', 32.885906)],
          (true, _, 'Warren Field House') => [row('Warren Field House', 32.88059718)],
          (true, _, 'Epstein Family Amphitheater') => [
            row('Epstein Family Amphitheater', 32.87893396),
            row('Amphitheater Kiosk', 32.87902511),
          ],
          (false, _, 'Sun God') => [
            row('Sun God, 1983', 32.878597),
            row('Sun God Lounge', 32.879803),
            row('ACS Sun God Lounge', 32.880043),
            row('Sun God Stroll Trailhead', 32.1),
          ],
          (true, _, 'Birch Aquarium') => [
            row('Birch Aquarium at Scripps', 32.86584392),
            row('Birch Aquarium Booth', 32.86639241),
            row('Splash Cafe at Birch Aquarium', 32.8657775),
          ],
          _ => <Map<String, dynamic>>[],
        };
        return http.Response(jsonEncode({'results': results}), 200);
      }),
    );
  });

  test(
    'fetchRecreationResults keeps local pins when every backend request fails',
    () => http.runWithClient(() async {
      final results = await EsriMapSearchService.fetchRecreationResults();
      expect(results.map((result) => result.name), unorderedEquals(localRecreationNames));
    }, () => MockClient((request) async => http.Response('Unavailable', 503))),
  );

  // Class requests carry `class`; curated requests carry `q`.
  for (final (failing, expected) in [
    ('class', ['TEC Cafe', 'RIMAC']),
    ('q', ['Sun God Stroll Trailhead', 'Triton Track']),
  ]) {
    test(
      'fetchRecreationResults keeps the surviving legs when $failing requests fail',
      () => http.runWithClient(
        () async {
          final results = await EsriMapSearchService.fetchRecreationResults();
          expect(results.map((r) => r.name), unorderedEquals([...expected, ...localRecreationNames]));
        },
        () => MockClient((request) async {
          final params = request.url.queryParameters;
          if (params.containsKey(failing)) return http.Response('Unavailable', 503);
          Map<String, dynamic> row(String name, double lat) => {'name': name, 'latitude': lat, 'longitude': -117.23};
          final isBuildings = request.url.path.endsWith('/buildings');
          final results = switch ((isBuildings, params['class'], params['q'])) {
            (false, 'Recreation Facilities', _) => [row('Sun God Stroll Trailhead', 32.1)],
            (false, 'Athletic Facilities', _) => [row('Triton Track', 32.2)],
            (false, _, 'TEC Cafe') => [row('TEC Cafe', 32.3)],
            (true, _, 'RIMAC') => [row('RIMAC', 32.5)],
            _ => <Map<String, dynamic>>[],
          };
          return http.Response(jsonEncode({'results': results}), 200);
        }),
      ),
    );
  }

  test(
    'fetchRecreationResults lets the curated building win over a same-place POI',
    () => http.runWithClient(
      () async {
        final results = await EsriMapSearchService.fetchRecreationResults();
        expect(results.map((r) => r.name), unorderedEquals(['RIMAC', ...localRecreationNames]));
        expect(results.first.source, MapSearchSource.building);
      },
      () => MockClient((request) async {
        final params = request.url.queryParameters;
        final rimac = {'name': 'RIMAC', 'latitude': 32.5, 'longitude': -117.23};
        final isCuratedBuilding = request.url.path.endsWith('/buildings') && params['q'] == 'RIMAC';
        final isAthleticPoi = params['class'] == 'Athletic Facilities';
        return http.Response(
          jsonEncode({
            'results': isCuratedBuilding || isAthleticPoi ? [rimac] : [],
          }),
          200,
        );
      }),
    ),
  );

  test(
    'fetchRecreationResults prefers a backend record over a local pin with different coordinates',
    () => http.runWithClient(
      () async {
        final results = await EsriMapSearchService.fetchRecreationResults();
        expect(results.map((result) => result.name), unorderedEquals(localRecreationNames));
        final park = results.singleWhere((result) => result.name == 'Triton Bar Park');
        expect(park.latitude, 32.8779);
        expect(park.longitude, -117.2419);
      },
      () => MockClient(
        (request) async => http.Response(
          jsonEncode({
            'results': request.url.queryParameters['class'] == 'Recreation Facilities'
                ? [
                    {'name': 'Triton Bar Park', 'latitude': 32.8779, 'longitude': -117.2419},
                  ]
                : [],
          }),
          200,
        ),
      ),
    ),
  );
}
