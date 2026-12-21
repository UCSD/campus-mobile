/// Runtime switches can disable shipped features; compile-time caps still apply.
class EsriMapRuntimeControls {
  const EsriMapRuntimeControls({
    this.mapEnabled = true,
    this.alternateBasemapsEnabled = true,
    this.operationalLayersEnabled = true,
    this.locationTrackingEnabled = true,
    this.scenesEnabled = false,
    this.layers = const {},
  });

  final bool mapEnabled;
  final bool alternateBasemapsEnabled;
  final bool operationalLayersEnabled;
  final bool locationTrackingEnabled;
  final bool scenesEnabled;
  final Map<String, bool> layers;

  bool layerEnabled(String key) => operationalLayersEnabled && (layers[key] ?? true);

  factory EsriMapRuntimeControls.fromJson(Map<String, dynamic> json) {
    bool flag(String key, bool fallback) {
      final value = json[key];
      if (value == null) return fallback;
      if (value is! bool) throw FormatException('Invalid map control: $key');
      return value;
    }

    final rawLayers = json['layers'] ?? <String, bool>{};
    if (rawLayers is! Map || rawLayers.entries.any((entry) => entry.key is! String || entry.value is! bool)) {
      throw const FormatException('Invalid map layer controls');
    }
    return EsriMapRuntimeControls(
      mapEnabled: flag('mapEnabled', true),
      alternateBasemapsEnabled: flag('alternateBasemapsEnabled', true),
      operationalLayersEnabled: flag('operationalLayersEnabled', true),
      locationTrackingEnabled: flag('locationTrackingEnabled', true),
      scenesEnabled: flag('scenesEnabled', false),
      layers: Map.unmodifiable(Map<String, bool>.from(rawLayers)),
    );
  }

  Map<String, dynamic> toJson() => {
    'mapEnabled': mapEnabled,
    'alternateBasemapsEnabled': alternateBasemapsEnabled,
    'operationalLayersEnabled': operationalLayersEnabled,
    'locationTrackingEnabled': locationTrackingEnabled,
    'scenesEnabled': scenesEnabled,
    'layers': layers,
  };

  bool sameAs(EsriMapRuntimeControls other) =>
      mapEnabled == other.mapEnabled &&
      alternateBasemapsEnabled == other.alternateBasemapsEnabled &&
      operationalLayersEnabled == other.operationalLayersEnabled &&
      locationTrackingEnabled == other.locationTrackingEnabled &&
      scenesEnabled == other.scenesEnabled &&
      layers.length == other.layers.length &&
      layers.entries.every((entry) => other.layers[entry.key] == entry.value);
}
