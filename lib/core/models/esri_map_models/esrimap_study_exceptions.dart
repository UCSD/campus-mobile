/// Shared query model for hand-audited locations used by Recreation.
/// Study location data lives in assets/esri_map_assets/studyExceptions.json.

/// Which endpoint a curated location entry queries.
enum StudyExceptionSource {
  /// Queries the POI search endpoint.
  poi,

  /// Queries the buildings search endpoint.
  buildings,
}

/// One hand-audited location queried by name.
class StudyException {
  /// Query term sent to the search endpoint.
  final String queryTerm;

  /// Endpoint this entry queries.
  final StudyExceptionSource source;

  /// Exact result names (case-insensitive) to accept from the query.
  final List<String> matchNames;

  /// Provenance or approximation note for future maintainers.
  final String note;

  /// Constructs a [StudyException] instance.
  const StudyException({required this.queryTerm, required this.source, required this.matchNames, required this.note});

  /// Whether [name] equals one of the match names, case-insensitively.
  bool matches(String name) => matchNames.any((m) => m.trim().toLowerCase() == name.trim().toLowerCase());
}
