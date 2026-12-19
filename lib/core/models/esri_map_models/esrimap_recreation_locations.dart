/// ============================================================================
/// File: esrimap_recreation_locations.dart
/// Description: Hand-audited UCSD Recreation locations, queried alongside the
///              Recreation and Athletic POI classes by the Recreation quick
///              search.
/// ============================================================================
///
/// Provenance: hand-compiled from https://recreation.ucsd.edu/facilities/ and
/// https://recreation.ucsd.edu/tec/ against a live API audit on 2026-12-18;
/// every matchName was verified against a live response. Backend data
/// enrichment is the proper long-term fix. This table should shrink over time,
/// not grow.
/// Additional field, event, and landmark entries were verified against the
/// live API on 2026-12-19.
///
/// Known gaps: these Recreation locations have neither backend records nor
/// verified local pins. Backend additions can become exact-name entries;
/// temporary local pins require verified coordinates and a source link.
/// - TEC2
/// - Triton Fit Park
/// - Muir Basketball Courts
/// - Muir Roller Rink
/// - Muir Sand Volleyball Courts
/// - Warren/Coast Tennis/Pickleball Courts
/// - Triton Soccer Stadium
/// - Triton Softball Field

import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_study_exceptions.dart';

/// The hand-audited location table for the Recreation quick search.
///
/// Reuses [StudyException] and [StudyExceptionSource] as-is: the entry shape
/// (query term, source, exact match names, note) is identical.
class RecreationLocations {
  /// Temporary pins verified from supplied Google Maps place links.
  /// Remove each local entry when the backend provides its location.
  static const String localAssetPath = 'assets/esri_map_assets/recreationLocations.json';

  /// All Recreation entries, in table order.
  static const List<StudyException> entries = [
    StudyException(
      queryTerm: 'RIMAC',
      source: StudyExceptionSource.buildings,
      matchNames: ['RIMAC'],
      note: 'RIMAC: includes LionTree Arena; other buildings matching the query are excluded by the exact match',
    ),
    StudyException(
      queryTerm: 'RIMAC Field',
      source: StudyExceptionSource.poi,
      matchNames: ['RIMAC Field'],
      note: 'Recreation field filed under Sustainability',
    ),
    StudyException(
      queryTerm: 'RIMAC Annex',
      source: StudyExceptionSource.buildings,
      matchNames: ['RIMAC Annex'],
      note: 'RIMAC Annex: proxy for Triton Esports Center (TEC) and Glider Lounge',
    ),
    StudyException(
      queryTerm: 'TEC Cafe',
      source: StudyExceptionSource.poi,
      matchNames: ['TEC Cafe'],
      note: 'filed under Dining and Beverage - Coffee; description "TEC Cafe in RIMAC Annex"',
    ),
    StudyException(
      queryTerm: 'Main Gym',
      source: StudyExceptionSource.buildings,
      matchNames: ['Main Gymnasium'],
      note: 'Main Gymnasium: proxy for Spa',
    ),
    StudyException(
      queryTerm: 'Natatorium',
      source: StudyExceptionSource.buildings,
      matchNames: ['Natatorium'],
      note: 'Main Gym complex, indoor pool',
    ),
    StudyException(
      queryTerm: 'Recreation Gymnasium',
      source: StudyExceptionSource.buildings,
      matchNames: ['Recreation Gymnasium'],
      note: 'Main Gym complex; not on the Rec facilities page',
    ),
    StudyException(
      queryTerm: 'Canyonview',
      source: StudyExceptionSource.buildings,
      matchNames: ['Canyonview Aquatic and Climbing Wall Facility'],
      note:
          'Canyonview Aquatic Center: proxy for pool, Canyonview Fitness Gym, and Outback Climbing Center; '
          'the administration and filter buildings are excluded by the exact match',
    ),
    StudyException(
      queryTerm: 'Outback Adventures',
      source: StudyExceptionSource.buildings,
      matchNames: ['Outback Adventures'],
      note: 'Outback Adventures Rental Shop',
    ),
    StudyException(
      queryTerm: 'Mission Bay',
      source: StudyExceptionSource.buildings,
      matchNames: ['Mission Bay Aquatic'],
      note: 'Mission Bay Aquatic Center; off campus',
    ),
    StudyException(
      queryTerm: 'Warren Field House',
      source: StudyExceptionSource.buildings,
      matchNames: ['Warren Field House'],
      note: 'Warren Field House',
    ),
    StudyException(
      queryTerm: 'Epstein Family Amphitheater',
      source: StudyExceptionSource.buildings,
      matchNames: ['Epstein Family Amphitheater'],
      note: 'Outdoor event and performance venue',
    ),
    StudyException(
      queryTerm: 'Sun God',
      source: StudyExceptionSource.poi,
      matchNames: ['Sun God, 1983'],
      note: 'Stuart Collection landmark; excludes Sun God lounges',
    ),
    StudyException(
      queryTerm: 'Birch Aquarium',
      source: StudyExceptionSource.buildings,
      matchNames: ['Birch Aquarium at Scripps'],
      note: 'Uses the aquarium building; excludes the cafe, booth, and education trailer',
    ),
  ];
}
