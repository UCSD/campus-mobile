/// ============================================================================
/// File: esrimap_search_service.dart
/// Description: Service handling REST API requests for campus buildings & POIs,
///              as well as persisting recent search history to SharedPreferences.
/// ============================================================================

import 'dart:convert';
import 'dart:math' as math;

import 'package:arcgis_maps/arcgis_maps.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_config.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_recreation_locations.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_study_exceptions.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/map_search_result.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Service class managing location queries, POI class lookup, and local search history.
class EsriMapSearchService {
  /// Base API URL endpoint.
  static const String BASE_URL = 'https://appzxi70zi.execute-api.us-west-2.amazonaws.com/test/ArcGIS-Map';

  static const Duration _defaultRequestTimeout = Duration(seconds: 10);

  static const Duration mapPointRequestTimeout = Duration(seconds: 20);

  /// SharedPreferences key used to persist recent searches.
  static const String RECENT_SEARCHES_KEY = 'esri_map_recent_searches';

  /// SharedPreferences key used to persist cached building footprints.
  static const String _CACHED_BUILDINGS_KEY = 'esrimap_cached_buildings';

  /// Asset path for the app-managed Points of Interest layer.
  static const String POINTS_OF_INTEREST_ASSET_PATH = 'assets/esri_map_assets/pointsOfInterest.json';

  /// App-managed quick search backed entirely by the curated lecture-hall asset.
  static const String LECTURE_HALLS_CLASS = 'Lecture Halls';
  static const String LECTURE_HALLS_ASSET_PATH = 'assets/esri_map_assets/lectureHallBuildings.json';

  static List<MapSearchResult> _searches = [];
  static List<MapSearchResult> _cachedBuildings = [];
  static final Map<String, List<MapSearchResult>> _assetCache = {};

  /// Maximum number of recent searches retained.
  static const int MAX_RECENT_SEARCHES = 5;

  // ---------------------------------------------------------------------------
  // REST API Helpers
  // ---------------------------------------------------------------------------

  /// Performs an HTTP GET request to the specified [path] with optional query [params].
  static Future<Map<String, dynamic>> apiGet(
    String path, [
    Map<String, String>? params,
    Duration timeout = _defaultRequestTimeout,
  ]) async {
    final uri = Uri.parse('$BASE_URL/$path').replace(queryParameters: params);
    final response = await http.get(uri).timeout(timeout);
    final isResNotOk = response.statusCode != 200;
    if (isResNotOk) throw Exception('API error ${response.statusCode}: ${response.body}');
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  /// Performs an HTTP POST request to the specified [path] with a JSON [body].
  static Future<Map<String, dynamic>> apiPost(String path, Map<String, dynamic> body) async {
    final response = await http.post(
      Uri.parse('$BASE_URL/$path'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
    final isResNotOk = response.statusCode != 200;
    if (isResNotOk) throw Exception('API error ${response.statusCode}: ${response.body}');
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  // ---------------------------------------------------------------------------
  // Queries
  // ---------------------------------------------------------------------------

  /// Queries campus buildings matching the search string [query].
  static Future<List<MapSearchResult>> queryBuildings(String query) async {
    final data = await apiGet('buildings', {'q': query});
    return (data['results'] as List<dynamic>? ?? [])
        .map<MapSearchResult>((r) {
          return MapSearchResult(
            name: r['name'] as String? ?? 'Unknown Building',
            subtitle: r['subtitle'] as String? ?? 'Building',
            latitude: (r['latitude'] as num?)?.toDouble() ?? 0.0,
            longitude: (r['longitude'] as num?)?.toDouble() ?? 0.0,
            source: MapSearchSource.building,
            address: r['address'] as String? ?? '',
          );
        })
        .where((r) => r.latitude != 0.0 && r.longitude != 0.0)
        .toList();
  }

  /// Loads and caches the app-managed Points of Interest locations.
  static Future<List<MapSearchResult>> loadPointsOfInterest() => loadMapPointAsset(POINTS_OF_INTEREST_ASSET_PATH);

  /// Returns only the curated lecture halls and auditoriums, without any network requests.
  static Future<List<MapSearchResult>> fetchLectureHallResults() async =>
      dedupeMapPointResults(await loadMapPointAsset(LECTURE_HALLS_ASSET_PATH));

  /// Resolves an exact lecture-hall or auditorium name/code, including room codes such as GH 242.
  static Future<List<MapSearchResult>> queryLectureHalls(String query) async {
    final nameQuery = query.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
    if (nameQuery.isEmpty) return [];
    final codeQuery = nameQuery.replaceAll(' ', '');
    final results = await fetchLectureHallResults();
    return results.where((result) {
      if (result.name.toLowerCase() == nameQuery) return true;
      return result.subtitle.split('/').any((code) {
        final normalized = code.trim().toLowerCase();
        return normalized.replaceAll(' ', '') == codeQuery || normalized.split(' ').first == nameQuery;
      });
    }).toList();
  }

  /// Uses the local catalog for known lecture-hall names/codes, otherwise searches the backend.
  static Future<List<MapSearchResult>> fetchSearchResults(String query) async {
    final lectureHalls = await _optionalLeg(queryLectureHalls(query));
    if (lectureHalls != null && lectureHalls.isNotEmpty) return lectureHalls;
    final results = await Future.wait([queryBuildings(query), queryPOIs(query)]);
    return [...results[0], ...results[1]];
  }

  /// Loads and caches a map-point detail asset at [path].
  static Future<List<MapSearchResult>> loadMapPointAsset(String path) async {
    final cached = _assetCache[path];
    if (cached != null) return cached;

    final raw = await rootBundle.loadString(path);
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final results = (data['results'] as List<dynamic>? ?? [])
        .map<MapSearchResult>((entry) {
          final json = entry as Map<String, dynamic>;
          return MapSearchResult(
            name: json['name'] as String? ?? '',
            subtitle: json['subtitle'] as String? ?? '',
            address: json['address'] as String? ?? '',
            latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
            longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
            source: json['source'] == 'poi' ? MapSearchSource.poi : MapSearchSource.building,
            description: json['description'] as String? ?? '',
            websiteUrl: json['websiteUrl'] as String?,
          );
        })
        .where((result) => result.latitude != 0.0 && result.longitude != 0.0)
        .toList(growable: false);

    _assetCache[path] = results;
    return results;
  }

  /// Resolves one configured map-point source into map results.
  static Future<List<MapSearchResult>> loadMapPointResults(MapPointSource source) async {
    final results = await _loadMapPointResults(source);
    return filterMapPointResults(results, source);
  }

  static Future<List<MapSearchResult>> _loadMapPointResults(MapPointSource source) async {
    switch (source.kind) {
      case 'asset':
        return loadMapPointAsset(source.value!);
      case 'poiClass':
        return queryPOIsByClass(source.value!, limit: source.limit, timeout: mapPointRequestTimeout);
      case 'poiQuery':
        return queryPOIs(source.value!, limit: source.limit, timeout: mapPointRequestTimeout);
      case 'poiClasses':
        return loadPoiClasses(source.values, limit: source.limit);
      case 'sources':
        return loadCompositeResults(source.sources);
      default:
        throw ArgumentError.value(source.kind, 'kind', 'Unsupported map point source');
    }
  }

  /// Keeps rows whose subtitle contains the configured substring.
  static List<MapSearchResult> filterMapPointResults(List<MapSearchResult> results, MapPointSource source) {
    final filter = source.subtitleContains;
    if (filter == null || filter.isEmpty) return results;

    final needle = filter.toLowerCase();
    return results.where((result) => result.subtitle.toLowerCase().contains(needle)).toList();
  }

  /// Fetches all available POI class strings from the backend.
  static Future<List<String>> fetchAllPoiClasses() async {
    try {
      final data = await apiGet('poi/classes');
      return (data['classes'] as List<dynamic>? ?? []).map((c) => c as String).toList();
    } catch (e) {
      debugPrint('Failed to fetch POI classes: $e');
      return [];
    }
  }

  /// Queries POIs matching the search string [query], up to [limit] results.
  static Future<List<MapSearchResult>> queryPOIs(
    String query, {
    int limit = 500,
    Duration timeout = _defaultRequestTimeout,
  }) async {
    final data = await apiGet('poi', {'q': query, 'limit': '$limit'}, timeout);
    return parsePOIResults(data);
  }

  /// Queries POIs belonging to a specific [classValue] (e.g. "Dining", "Parking"),
  /// up to [limit] results.
  static Future<List<MapSearchResult>> queryPOIsByClass(
    String classValue, {
    int limit = 500,
    Duration timeout = _defaultRequestTimeout,
  }) async {
    final data = await apiGet('poi', {'class': classValue, 'limit': '$limit'}, timeout);
    return parsePOIResults(data);
  }

  /// Queries several POI classes in parallel and deduplicates the results.
  static Future<List<MapSearchResult>> loadPoiClasses(List<String> classes, {required int limit}) async {
    final lists = await Future.wait(
      classes.map((value) => queryPOIsByClass(value, limit: limit, timeout: mapPointRequestTimeout)),
    );
    return dedupeMapPointResults(lists.expand((list) => list));
  }

  /// Loads every nested source in configured order and deduplicates the results.
  static Future<List<MapSearchResult>> loadCompositeResults(List<MapPointSource> sources) async {
    final lists = await Future.wait(sources.map(loadMapPointResults));
    return dedupeMapPointResults(lists.expand((list) => list));
  }

  /// Drops rows that share a name and coordinates.
  static List<MapSearchResult> dedupeMapPointResults(Iterable<MapSearchResult> results) {
    final seen = <String>{};
    return [
      for (final result in results)
        if (seen.add('${result.name}|${result.latitude}|${result.longitude}')) result,
    ];
  }

  /// Parses raw JSON response maps into a list of [MapSearchResult] objects.
  static List<MapSearchResult> parsePOIResults(Map<String, dynamic> data) {
    return (data['results'] as List<dynamic>? ?? [])
        .map<MapSearchResult>((r) {
          return MapSearchResult(
            name: r['name'] as String? ?? 'Unknown POI',
            subtitle: r['subtitle'] as String? ?? '',
            latitude: (r['latitude'] as num?)?.toDouble() ?? 0.0,
            longitude: (r['longitude'] as num?)?.toDouble() ?? 0.0,
            source: MapSearchSource.poi,
            description: r['description'] as String? ?? '',
            websiteUrl: r['websiteUrl'] as String?,
          );
        })
        .where((r) => r.latitude != 0.0 && r.longitude != 0.0)
        .toList();
  }

  /// Merges the Study aggregation legs into a single deduplicated result list.
  ///
  /// The Student Services and Computer Lab legs fetch broader datasets, so only
  /// results filed under the study subcategories are kept; library POIs and
  /// library buildings are already scoped to study locations. The [exceptions]
  /// list is appended as-is and bypasses the subtitle filters by design.
  static List<MapSearchResult> mergeStudyResults({
    required List<MapSearchResult> libraryBuildings,
    required List<MapSearchResult> studentServices,
    required List<MapSearchResult> computerLabs,
    List<MapSearchResult> exceptions = const [],
  }) {
    final lounges = studentServices.where((r) => r.subtitle.toLowerCase().contains('lounges'));
    final labs = computerLabs.where((r) => r.subtitle.toLowerCase().contains('computer labs'));

    final uniqueNames = <String>{};
    return [...libraryBuildings, ...lounges, ...labs, ...exceptions].where((r) => uniqueNames.add(r.name)).toList();
  }

  /// POI class used by the Dining chip; Food display/search logic overlays it.
  static const String DINING_AND_BEVERAGE_CLASS = 'Dining and Beverage';

  /// Fetches Food results by combining the curated Dining and Beverage class
  /// with the backend legs needed for dining halls, vending machines, markets,
  /// and the food pantry. Individual leg failures degrade to partial results;
  /// a complete request failure throws so the UI can report a loading error.
  static Future<List<MapSearchResult>> fetchFoodResults() async {
    final legResults = await Future.wait([
      _optionalLeg(queryPOIsByClass(DINING_AND_BEVERAGE_CLASS)),
      _optionalLeg(queryBuildings('dining')),
      _optionalLeg(queryPOIs('vending')),
      _optionalLeg(queryPOIs('market')),
      _optionalLeg(queryPOIs('pantry')),
      // This dining hall has no "dining" alias in the buildings dataset.
      _optionalLeg(queryBuildings('64 Degrees')),
    ]);
    if (legResults.every((leg) => leg == null)) throw Exception('All Food search requests failed.');
    final legs = legResults.map((leg) => leg ?? const <MapSearchResult>[]).toList();

    return mergeFoodResults(
      diningAndBeverage: legs[0],
      diningBuildings: [...legs[1], ...legs[5]],
      vendingMachines: legs[2],
      markets: legs[3],
      foodPantries: legs[4],
    );
  }

  /// Merges Food aggregation legs into a single deduplicated result list.
  ///
  /// The Dining and Beverage leg is already curated by the backend. Extra
  /// keyword legs are validated by subtitle so matches such as "Park & Market"
  /// or hydration locations do not leak into Food results.
  static List<MapSearchResult> mergeFoodResults({
    required List<MapSearchResult> diningAndBeverage,
    required List<MapSearchResult> diningBuildings,
    required List<MapSearchResult> vendingMachines,
    required List<MapSearchResult> markets,
    List<MapSearchResult> foodPantries = const [],
  }) {
    final scopedDiningBuildings = diningBuildings.where(
      (r) =>
          r.name.trim().toLowerCase() == '64 degrees' ||
          '${r.name} ${r.subtitle} ${r.description}'.toLowerCase().contains('dining'),
    );
    final scopedVendingMachines = vendingMachines.where(
      (r) => '${r.name} ${r.subtitle} ${r.description}'.toLowerCase().contains('vending'),
    );
    final scopedMarkets = markets.where((r) => r.subtitle.toLowerCase().contains('market'));
    final scopedFoodPantries = foodPantries.where((r) => r.name.toLowerCase().contains('food pantry'));

    final uniqueKeys = <String>{};
    return [
      ...diningAndBeverage,
      ...scopedDiningBuildings,
      ...scopedVendingMachines,
      ...scopedMarkets,
      ...scopedFoodPantries,
    ].where((r) => uniqueKeys.add('${r.name}|${r.latitude}|${r.longitude}')).toList();
  }

  /// POI class holding the Recreation trailheads.
  static const String RECREATION_CLASS = 'Recreation Facilities';

  /// POI class holding the athletics venues (track, ballpark, arena, tennis courts).
  static const String ATHLETIC_CLASS = 'Athletic Facilities';

  /// Fetches Recreation results from the two backend POI classes plus the
  /// hand-audited [RecreationLocations] table and verified local pins.
  /// Individual source failures degrade to partial results; a failure of every
  /// source throws so the UI can report a loading error.
  static Future<List<MapSearchResult>> fetchRecreationResults() async {
    final legs = await Future.wait([
      _optionalLeg(queryPOIsByClass(RECREATION_CLASS)),
      _optionalLeg(queryPOIsByClass(ATHLETIC_CLASS)),
      _optionalLeg(fetchCuratedLocations(RecreationLocations.entries)),
      _optionalLeg(loadMapPointAsset(RecreationLocations.localAssetPath)),
    ]);
    if (legs.every((leg) => leg == null)) throw Exception('All Recreation search sources failed.');
    // Curated first so building records win the dedupe over same-place POIs.
    final backendResults = dedupeMapPointResults([...?legs[2], ...?legs[0], ...?legs[1]]);
    final backendNames = backendResults.map((result) => result.name.trim().toLowerCase()).toSet();
    return [
      ...backendResults,
      ...?legs[3]?.where((result) => !backendNames.contains(result.name.trim().toLowerCase())),
    ];
  }

  /// Runs one aggregation leg, returning null to distinguish failure from empty success.
  static Future<List<MapSearchResult>?> _optionalLeg(Future<List<MapSearchResult>> leg) async {
    try {
      return await leg;
    } catch (e) {
      debugPrint('Search leg failed: $e');
      return null;
    }
  }

  /// Loads the hand-audited Study exception entries from the local asset.
  static Future<List<MapSearchResult>> fetchStudyExceptions() =>
      loadMapPointAsset('assets/esri_map_assets/studyExceptions.json');

  /// Fetches hand-audited [entries] in parallel, keeping only results whose
  /// names match an entry exactly. Each entry is guarded so one failed request
  /// does not drop the others; throws only when every entry failed.
  static Future<List<MapSearchResult>> fetchCuratedLocations(List<StudyException> entries) async {
    final lists = await Future.wait(
      entries.map((entry) async {
        try {
          final results = entry.source == StudyExceptionSource.poi
              ? await queryPOIs(entry.queryTerm)
              : await queryBuildings(entry.queryTerm);
          return results.where((r) => entry.matches(r.name)).toList();
        } catch (e) {
          debugPrint('Curated location query failed (${entry.queryTerm}): $e');
          return null;
        }
      }),
    );
    if (lists.isNotEmpty && lists.every((results) => results == null)) {
      throw Exception('All curated location queries failed.');
    }
    return lists.expand((results) => results ?? const <MapSearchResult>[]).toList();
  }

  /// Loads cached building footprints from SharedPreferences.
  static Future<void> loadCachedBuildings() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(_CACHED_BUILDINGS_KEY);
    if (jsonStr != null) {
      try {
        final list = jsonDecode(jsonStr) as List<dynamic>;
        _cachedBuildings = list.map((e) {
          final result = MapSearchResult.fromJson(e as Map<String, dynamic>);
          // Reconstruct the Polygon footprint if rawGeometry is available
          dynamic footprintPolygon;
          if (result.rawGeometry != null) {
            final rings = result.rawGeometry!['rings'] as List<dynamic>?;
            if (rings != null) {
              try {
                final builder = PolygonBuilder(spatialReference: SpatialReference.wgs84);
                for (final ring in rings) {
                  final part = MutablePart(spatialReference: SpatialReference.wgs84);
                  for (final point in (ring as List<dynamic>)) {
                    final coords = point as List<dynamic>;
                    part.addPointXY(x: (coords[0] as num).toDouble(), y: (coords[1] as num).toDouble());
                  }
                  builder.parts.addPart(part);
                }
                footprintPolygon = builder.toGeometry();
              } catch (_) {}
            }
          }
          return MapSearchResult(
            name: result.name,
            subtitle: result.subtitle,
            latitude: result.latitude,
            longitude: result.longitude,
            source: result.source,
            address: result.address,
            description: result.description,
            websiteUrl: result.websiteUrl,
            footprint: footprintPolygon,
            rawGeometry: result.rawGeometry,
          );
        }).toList();
      } catch (e) {
        debugPrint('Failed to load cached buildings: $e');
      }
    }
  }

  /// Saves the current list of cached buildings to SharedPreferences.
  static Future<void> _saveCachedBuildings() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonList = _cachedBuildings.map((c) => c.toJson()).toList();
    await prefs.setString(_CACHED_BUILDINGS_KEY, jsonEncode(jsonList));
  }

  /// Identifies a building by performing a spatial intersection query at the given WGS84 coordinate.
  static Future<MapSearchResult?> identifyBuildingAtCoordinate(double lat, double lng) async {
    try {
      final point = ArcGISPoint(x: lng, y: lat, spatialReference: SpatialReference.wgs84);
      final now = DateTime.now().millisecondsSinceEpoch;

      for (int i = 0; i < _cachedBuildings.length; i++) {
        final cached = _cachedBuildings[i];
        if (cached.footprint != null) {
          final intersects = GeometryEngine.intersects(geometry1: point, geometry2: cached.footprint as Geometry);
          if (intersects) {
            // Check if cache is older than 30 days (30L * 24 * 60 * 60 * 1000)
            final isExpired = cached.fetchedAt == null || (now - cached.fetchedAt!) > 2592000000;
            if (!isExpired) {
              return cached;
            } else {
              // Expired, remove it so we fetch a fresh one
              _cachedBuildings.removeAt(i);
              break;
            }
          }
        }
      }

      final uri = Uri.parse(
        'https://admin-enterprise-gis.ucsd.edu/server/rest/services/Buildings/Buildings_Campus_Map/MapServer/2/query',
      );
      final response = await http.get(
        uri.replace(
          queryParameters: {
            'geometry': '$lng,$lat',
            'geometryType': 'esriGeometryPoint',
            'inSR': '4326',
            'spatialRel': 'esriSpatialRelIntersects',
            'distance': '15',
            'units': 'esriSRUnit_Foot',
            'outFields': '*',
            'returnGeometry': 'true',
            'outSR': '4326',
            'f': 'json',
          },
        ),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final features = data['features'] as List<dynamic>?;
        final hasFeatures = features != null && features.isNotEmpty;
        if (hasFeatures) {
          final attr = features.first['attributes'] as Map<String, dynamic>;

          final longName = attr['GIS.facTririgaBuildingInfo.FacilityLongName'] as String?;
          final shortName = attr['GIS.facTririgaBuildingInfo.FacilityShortName'] as String?;
          String name = (longName != null && longName.isNotEmpty) ? longName : (shortName ?? 'Unknown Building');
          String address = attr['GIS.facTririgaBuildingInfo.StreetAddress'] as String? ?? '';

          // Try to extract center of geometry if it's returned, otherwise fallback to tap location
          double resLat = lat;
          double resLng = lng;
          Polygon? footprintPolygon;

          final geom = features.first['geometry'] as Map<String, dynamic>?;
          if (geom != null) {
            final rings = geom['rings'] as List<dynamic>?;
            final hasRings = rings != null && rings.isNotEmpty;
            if (hasRings) {
              final firstRing = rings.first as List<dynamic>?;
              final hasFirstRing = firstRing != null && firstRing.isNotEmpty;
              if (hasFirstRing) {
                double minX = double.infinity, maxX = double.negativeInfinity;
                double minY = double.infinity, maxY = double.negativeInfinity;
                for (final point in firstRing) {
                  final coords = point as List<dynamic>;
                  final x = (coords[0] as num).toDouble();
                  final y = (coords[1] as num).toDouble();
                  if (x < minX) minX = x;
                  if (x > maxX) maxX = x;
                  if (y < minY) minY = y;
                  if (y > maxY) maxY = y;
                }
                resLng = (minX + maxX) / 2;
                resLat = (minY + maxY) / 2;
              }

              try {
                final builder = PolygonBuilder(spatialReference: SpatialReference.wgs84);
                for (final ring in rings) {
                  final part = MutablePart(spatialReference: SpatialReference.wgs84);
                  final ringPoints = ring as List<dynamic>;
                  for (final point in ringPoints) {
                    final coords = point as List<dynamic>;
                    part.addPointXY(x: (coords[0] as num).toDouble(), y: (coords[1] as num).toDouble());
                  }
                  builder.parts.addPart(part);
                }
                footprintPolygon = builder.toGeometry() as Polygon?;
              } catch (e) {
                debugPrint('Failed to parse polygon geometry: $e');
              }
            }
          }

          if (name == 'Unknown Building') {
            final fallbackUrl = Uri.parse(
              'https://admin-enterprise-gis.ucsd.edu/server/rest/services/Buildings/Buildings_Campus_Map/MapServer/0/query',
            );
            try {
              final fallbackRes = await http.get(
                fallbackUrl.replace(
                  queryParameters: {
                    'geometry': '$resLng,$resLat',
                    'geometryType': 'esriGeometryPoint',
                    'inSR': '4326',
                    'spatialRel': 'esriSpatialRelIntersects',
                    'distance': '100', // 100 feet from center of footprint
                    'units': 'esriSRUnit_Foot',
                    'outFields': '*',
                    'returnGeometry': 'false',
                    'f': 'json',
                  },
                ),
              );
              if (fallbackRes.statusCode == 200) {
                final fallbackData = jsonDecode(fallbackRes.body);
                final fallbackFeatures = fallbackData['features'] as List<dynamic>?;
                final hasFallbackFeatures = fallbackFeatures != null && fallbackFeatures.isNotEmpty;
                if (hasFallbackFeatures) {
                  final fbAttr = fallbackFeatures.first['attributes'] as Map<String, dynamic>;
                  final fbLong = fbAttr['GIS.facTririgaBuildingInfo.FacilityLongName'] as String?;
                  final fbShort = fbAttr['GIS.facTririgaBuildingInfo.FacilityShortName'] as String?;
                  final hasFbLong = fbLong != null && fbLong.isNotEmpty;
                  final hasFbShort = fbShort != null && fbShort.isNotEmpty;
                  if (hasFbLong) {
                    name = fbLong;
                  } else if (hasFbShort) {
                    name = fbShort;
                  }
                  final fbAddr = fbAttr['GIS.facTririgaBuildingInfo.StreetAddress'] as String?;
                  final hasFbAddr = fbAddr != null && fbAddr.isNotEmpty;
                  if (hasFbAddr) address = fbAddr;
                }
              }
            } catch (_) {}
          }

          final newResult = MapSearchResult(
            name: name,
            subtitle: 'Building',
            latitude: resLat,
            longitude: resLng,
            source: MapSearchSource.building,
            address: address,
            footprint: footprintPolygon,
            rawGeometry: geom,
            fetchedAt: DateTime.now().millisecondsSinceEpoch,
          );

          _cachedBuildings.add(newResult);
          _saveCachedBuildings();

          return newResult;
        }
      }
    } catch (e) {
      debugPrint('Failed to identify building at coordinate: $e');
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Viewport & Geographic Helpers
  // ---------------------------------------------------------------------------

  /// Filters a list of [results] down to those located within the specified [envelope].
  static List<MapSearchResult> filterToViewport(List<MapSearchResult> results, Envelope? envelope) {
    final isEnvelopeNull = envelope == null;
    if (isEnvelopeNull) return results;
    return results.where((r) {
      return r.latitude >= envelope.yMin &&
          r.latitude <= envelope.yMax &&
          r.longitude >= envelope.xMin &&
          r.longitude <= envelope.xMax;
    }).toList();
  }

  /// Calculates the Haversine distance in meters between two geographical WGS84 coordinates.
  static double distanceMeters(double lat1, double lng1, double lat2, double lng2) {
    const r = 6371000.0; // Earth radius in meters
    final dLat = (lat2 - lat1) * math.pi / 180;
    final dLng = (lng2 - lng1) * math.pi / 180;
    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * math.pi / 180) * math.cos(lat2 * math.pi / 180) * math.sin(dLng / 2) * math.sin(dLng / 2);
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  // ---------------------------------------------------------------------------
  // Recent Searches Persistence
  // ---------------------------------------------------------------------------

  /// Loads stored recent searches from [SharedPreferences].
  static Future<List<MapSearchResult>> loadRecentSearches() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(RECENT_SEARCHES_KEY);
    final hasJsonStr = jsonStr != null;
    if (hasJsonStr) {
      try {
        final list = jsonDecode(jsonStr) as List<dynamic>;
        return list.map((e) => MapSearchResult.fromJson(e as Map<String, dynamic>)).toList();
      } catch (_) {
        // Return empty on corrupt stored data
      }
    }
    return [];
  }

  /// Saves the current list of [searches] to [SharedPreferences].
  static Future<void> saveRecentSearches(List<MapSearchResult> searches) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = jsonEncode(searches.map((r) => r.toJson()).toList());
    await prefs.setString(RECENT_SEARCHES_KEY, jsonStr);
  }
}
