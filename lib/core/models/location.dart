/// Geospatial coordinates returned by campus APIs.
///
/// The dining API is inconsistent: most locations send `lat`/`lon` as strings,
/// some omit `coords` entirely, one sends nulls, and one sends the `0.0/0.0`
/// sentinel for an un-geocoded entry. Parsing therefore has to be total - a bad
/// pair should degrade to "location unknown", never throw and take the whole
/// payload down with it.
class Coordinates {
  double? lat;
  double? lon;

  Coordinates({this.lat, this.lon});

  factory Coordinates.fromJson(Map<String, dynamic> json) =>
      Coordinates(lat: _parseCoordinate(json["lat"]), lon: _parseCoordinate(json["lon"]));

  /// Reads one coordinate that may be a JSON number, a numeric string, an
  /// empty string, or null. Returns null when no number can be recovered.
  static double? _parseCoordinate(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is! String) return null;
    return double.tryParse(value.trim());
  }

  /// Whether this pair is finite, within geographic bounds, and can place a point on the campus map.
  ///
  /// `(0, 0)` counts as unusable: the dining API uses it for locations that
  /// were never geocoded, and treating it as real drops the marker in the Gulf
  /// of Guinea and makes distance sorting nonsense.
  bool get isUsable {
    final double? lat = this.lat;
    final double? lon = this.lon;
    if (lat == null || lon == null) return false;
    if (!lat.isFinite || !lon.isFinite) return false;
    if (lat < -90 || lat > 90 || lon < -180 || lon > 180) return false;
    return !(lat == 0 && lon == 0);
  }

  Map<String, dynamic> toJson() => {"lat": lat == null ? null : lat, "lon": lon == null ? null : lon};
}
