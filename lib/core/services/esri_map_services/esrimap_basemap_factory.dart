/// ============================================================================
/// File: esrimap_basemap_factory.dart
/// Description: Factory service constructing ArcGIS [Basemap] instances from
///              [EsriMapConfig] layer specifications.
/// ============================================================================

import 'package:arcgis_maps/arcgis_maps.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_basemaps.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_config.dart';

const defaultBasemapBackgroundItemId = 'de26a3cf4cc9451298ea173c4b324736';
const darkBasemapBackgroundItemId = '5e9b3685f4c24d8781073dd928ebda50';
const _publicBackgroundItemIds = {
  defaultBasemapBackgroundItemId,
  darkBasemapBackgroundItemId,
  '291da5eab3a0412593b66d384379f89f', // Legacy Light Gray background.
};

/// Remote configurations can still contain the old white canvas. It must not
/// be added over the colored background as a supplemental campus layer.
List<BaseLayerSpec> campusBasemapLayerSpecs(BasemapType type, EsriMapConfig config) =>
    config.basemaps[basemapKey(type)]?.baseLayers
        .where((layer) => layer.type == 'arcgisVectorTiled' && !_publicBackgroundItemIds.contains(layer.itemId))
        .toList() ??
    [];

/// Uses the item's published style directly, preserving its custom symbology.
/// Enterprise's default-style endpoint can return an error page; request the
/// published JSON style explicitly instead of relying on item indirection.
Uri vectorTileStyleUri(String portalUrl, String itemId) {
  final portal = Uri.parse(portalUrl);
  final path = portal.path.replaceFirst(RegExp(r'/+$'), '');
  return portal.replace(
    path: '$path/sharing/rest/content/items/$itemId/resources/styles/root.json',
    queryParameters: const {'f': 'json'},
  );
}

/// Constructs an ArcGIS [Basemap] for the requested [type] using configuration settings in [config].
///
/// To provide complete geographical background (coastlines, ocean, islands, regional streets)
/// without ever displaying "Map data not yet available" raster watermarks or requiring API keys:
/// 1. Public Esri Living Atlas Vector Tile base layers are used as the foundation (World Street Map / Dark Gray Canvas).
///    Vector tiles scale seamlessly to building/room level (Level 22+) without tile cutoff watermarks.
/// 2. Custom UC San Diego campus vector tile layers are layered directly on top to display campus-specific facilities.
Basemap buildBasemap(
  BasemapType type,
  EsriMapConfig config, {
  void Function(Loadable)? trackResource,
  bool includeCampusLayers = true,
}) {
  // 1. Satellite & Blueprint Basemaps: Use modern BasemapStyle for optimized CDN
  // routing and faster raster loading.
  switch (type) {
    case BasemapType.satellite:
      return Basemap.withStyle(BasemapStyle.arcGISImagery);
    case BasemapType.blueprint:
      return Basemap.withStyle(BasemapStyle.openBlueprint);
    default:
      break;
  }

  final basemap = Basemap();

  // 2. Global Public Vector Tile Base (Coastlines, ocean, off-campus streets, islands)
  // Living Atlas Item IDs (100% public, keyless vector tile services hosted by Esri):
  // - World Street Map: de26a3cf4cc9451298ea173c4b324736
  // - Dark Gray Canvas Base:  5e9b3685f4c24d8781073dd928ebda50
  final globalBaseItemId = switch (type) {
    BasemapType.dark => darkBasemapBackgroundItemId,
    _ => defaultBasemapBackgroundItemId,
  };

  ArcGISVectorTiledLayer ownedVectorLayer(String portalUrl, String itemId) {
    final layer = ArcGISVectorTiledLayer.withUri(vectorTileStyleUri(portalUrl, itemId));
    trackResource?.call(layer);
    return layer;
  }

  final globalLayer = ownedVectorLayer('https://www.arcgis.com', globalBaseItemId);
  basemap.baseLayers.add(globalLayer);

  if (includeCampusLayers) {
    basemap.baseLayers.addAll(buildCampusBasemapLayers(type, config, trackResource: trackResource));
  }
  return basemap;
}

// 3. Custom UC San Diego Campus Vector Tile Layer (campus buildings, walkways, landscaping)
/// Builds supplemental campus detail independently of the public background.
List<ArcGISVectorTiledLayer> buildCampusBasemapLayers(
  BasemapType type,
  EsriMapConfig config, {
  void Function(Loadable)? trackResource,
}) {
  final layers = <ArcGISVectorTiledLayer>[];
  ArcGISVectorTiledLayer ownedVectorLayer(String portalUrl, String itemId) {
    final layer = ArcGISVectorTiledLayer.withUri(vectorTileStyleUri(portalUrl, itemId));
    trackResource?.call(layer);
    return layer;
  }

  final portalUrl = config.portals['age'] ?? 'https://admin-enterprise-gis.ucsd.edu/portal';
  final campusVectorLayers = campusBasemapLayerSpecs(type, config);

  if (campusVectorLayers.isNotEmpty) {
    for (final layer in campusVectorLayers) {
      final pUrl = layer.portalKey != null ? config.portals[layer.portalKey!] : portalUrl;
      var hasValidUrlAndId = pUrl != null && layer.itemId != null;
      if (hasValidUrlAndId) {
        final campusLayer = ownedVectorLayer(pUrl, layer.itemId!);
        layers.add(campusLayer);
      }
    }
  } else {
    // Fallback: Append known UCSD campus vector tile layer IDs
    final fallbackItemId = switch (type) {
      BasemapType.dark => '09d7b3934b6c4c2cad8380c04e08c1b1',
      _ => 'e19f33d2c1f44967aef673306c483913',
    };

    final fallbackLayer = ownedVectorLayer(portalUrl, fallbackItemId);
    layers.add(fallbackLayer);
  }

  return layers;
}
