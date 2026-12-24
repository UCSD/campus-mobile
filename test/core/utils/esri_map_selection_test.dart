import 'package:campus_mobile_experimental/core/models/esri_map_models/map_search_result.dart';
import 'package:campus_mobile_experimental/core/utils/esri_map_selection.dart';
import 'package:flutter_test/flutter_test.dart';

MapSearchResult location(String name) =>
    MapSearchResult(name: name, subtitle: '', latitude: 32.88, longitude: -117.23, source: MapSearchSource.poi);

void main() {
  test('selection outside the marker cap is restored first while the full result list stays intact', () {
    final results = List.generate(500, (index) => location('Location $index'));
    final selected = results.last;
    final prioritized = prioritizeMapSelection(results, selected);
    expect(prioritized.first, same(selected));
    expect(prioritized, hasLength(500));
    expect(prioritized.take(250), contains(selected));
    expect(results.first.name, 'Location 0');
    expect(results.last, same(selected));
  });

  test('a separately identified selection replaces its matching marker without dropping other results', () {
    final results = [location('Library'), location('Parking')];
    final selected = location('Library');
    final prioritized = prioritizeMapSelection(results, selected);
    expect(prioritized, [selected, results.last]);
    expect(prioritizeMapSelection(results, location('New location')), hasLength(3));
    expect(prioritizeMapSelection(results, null), results);
  });
}
