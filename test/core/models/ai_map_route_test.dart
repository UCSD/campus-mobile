import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_ai_search_model.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/map_search_result.dart';
import 'package:campus_mobile_experimental/core/services/esri_map_services/esrimap_route_service.dart';
import 'package:flutter_test/flutter_test.dart';

AiSearchResult location(String name, double latitude) =>
    AiSearchResult(name: name, subtitle: '', address: '', latitude: latitude, longitude: -117.2);

void main() {
  test('suggested order excludes unrelated search results', () {
    final response = AiSearchResponse(
      message: '',
      results: [location('C', 32.9), location('Unrelated', 33), location('A', 32.7), location('B', 32.8)],
      routeStopNames: ['A', 'B', 'C'],
    );
    expect(response.resolvedRouteStops!.map((stop) => stop.name), ['A', 'B', 'C']);
    expect(response.resolvedRouteStops!.map((stop) => stop.latitude), [32.7, 32.8, 32.9]);
  });

  test('explicit route coordinates locate stops absent from search results', () {
    final response = AiSearchResponse(
      message: '',
      results: [],
      routeStopNames: ['A', 'B', 'C'],
      routeStopCoords: [
        AiSearchRouteStop(lat: 32.7, lon: -117.1),
        AiSearchRouteStop(lat: 32.8, lon: -117.2),
        AiSearchRouteStop(lat: 32.9, lon: -117.3),
      ],
    );
    expect(response.resolvedRouteStops!.map((stop) => stop.longitude), [-117.1, -117.2, -117.3]);
  });

  test('missing or invalid stops cannot silently create a shorter route', () {
    expect(
      AiSearchResponse(
        message: '',
        results: [location('A', 32.7)],
        routeStopNames: ['A', 'Missing'],
      ).resolvedRouteStops,
      isNull,
    );
    expect(
      AiSearchResponse(
        message: '',
        results: [],
        routeStopNames: ['A'],
        routeStopCoords: [AiSearchRouteStop(lat: double.nan, lon: -117)],
      ).resolvedRouteStops,
      isNull,
    );
    expect(AiSearchResponse(message: '', results: [], routeStopNames: []).resolvedRouteStops, isNull);
  });

  test('names normalize and repeated itinerary stops preserve their positions', () {
    final response = AiSearchResponse(
      message: '',
      results: [location('Geisel', 32.7), location('Price Center', 32.8)],
      routeStopNames: [' geisel ', 'PRICE CENTER', 'Geisel'],
    );
    expect(response.resolvedRouteStops!.map((stop) => stop.latitude), [32.7, 32.8, 32.7]);
  });

  test('API response without optional coordinates resolves named results', () {
    final response = AiSearchResponse.fromJson({
      'message': '',
      'results': [
        {'name': 'A', 'latitude': 32.7, 'longitude': -117.2},
      ],
      'suggestedRoute': {
        'stops': ['A'],
      },
    });
    expect(response.resolvedRouteStops!.single.name, 'A');
  });

  test('route service submits all intermediate coordinates in order', () {
    final destination = MapSearchResult(
      name: 'D',
      subtitle: '',
      latitude: 32.9,
      longitude: -117.3,
      source: MapSearchSource.poi,
    );
    final via = [
      MapSearchResult(name: 'B', subtitle: '', latitude: 32.7, longitude: -117.1, source: MapSearchSource.poi),
      MapSearchResult(name: 'C', subtitle: '', latitude: 32.8, longitude: -117.2, source: MapSearchSource.poi),
    ];
    expect(
      EsriMapRouteService.routeCoordinates(originLatLng: (32.6, -117.0), destination: destination, waypoints: via),
      [(32.6, -117.0), (32.7, -117.1), (32.8, -117.2), (32.9, -117.3)],
    );
    expect(EsriMapRouteService.routeCoordinates(originLatLng: (32.6, -117.0), destination: destination), [
      (32.6, -117.0),
      (32.9, -117.3),
    ]);
  });
}
