import 'package:campus_mobile_experimental/core/models/esri_map_models/map_search_result.dart';
import 'package:campus_mobile_experimental/core/services/esri_map_services/esrimap_search_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
}
