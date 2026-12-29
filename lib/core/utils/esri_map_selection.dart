import 'package:campus_mobile_experimental/core/models/esri_map_models/map_search_result.dart';

/// Keeps the selected location inside the marker budget without truncating results.
List<MapSearchResult> prioritizeMapSelection(List<MapSearchResult> results, MapSearchResult? selected) {
  if (selected == null) return results.toList();
  return [
    selected,
    ...results.where(
      (result) =>
          result.name != selected.name ||
          result.latitude != selected.latitude ||
          result.longitude != selected.longitude ||
          result.source != selected.source,
    ),
  ];
}
