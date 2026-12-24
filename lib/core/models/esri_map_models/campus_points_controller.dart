import 'package:flutter/foundation.dart';
import 'esrimap_config.dart';
import 'esrimap_runtime_controls.dart';
import '../../utils/esri_map_feature_flags.dart';

List<MapEntry<String, LayerEntry>> availableCampusPointEntries(EsriMapConfig config, EsriMapRuntimeControls controls) =>
    !FeatureFlags.MAP_OPERATIONAL_LAYERS_ENABLED || !controls.operationalLayersEnabled
    ? const []
    : [
        for (final key in CampusPointsController.categoryKeys)
          if (config.layers[key] case final entry?
              when entry.isMapPointDetail && entry.dataSource != null && controls.layerEnabled(key))
            MapEntry(key, entry),
      ];

/// Owns one selected campus category independently of its map visibility.
/// Cached results never imply selection; superseded loads cannot change it.
class CampusPointsController<T> extends ChangeNotifier {
  CampusPointsController({required this.load, required this.results});

  static const categoryKeys = ['pointsOfInterest', 'usefulPoints', 'academicPoints', 'studentResidentPoints'];

  final Future<List<T>> Function(String key) load;
  final Map<String, List<T>> results;
  List<String> _available = const [];
  bool enabled = false;
  bool showOnMap = true;
  String? selectedKey;
  bool loading = false;
  Object? error;
  int _revision = 0;
  bool _suspended = true;
  bool _disposed = false;

  List<String> get available => _available;
  List<T> get selectedResults => results[selectedKey] ?? const [];
  bool get hasLoaded => results.containsKey(selectedKey);
  bool get showsPoints => enabled && showOnMap;
  List<T> displayedResults({bool suppressed = false, int limit = 250}) =>
      showsPoints && !suppressed ? selectedResults.take(limit).toList() : const [];

  /// Restores user choices, not a pending request or an open selector.
  void restore({
    required bool? enabled,
    required bool showOnMap,
    required String? selectedKey,
    Iterable<String> legacyVisibleLayers = const [],
  }) {
    this.enabled = enabled ?? legacyVisibleLayers.any(categoryKeys.contains);
    this.showOnMap = showOnMap;
    this.selectedKey = selectedKey;
  }

  void configure(Iterable<String> keys) {
    final next = categoryKeys.where(keys.contains).toList(growable: false);
    final validSelection = next.isEmpty ? selectedKey == null && !enabled : next.contains(selectedKey);
    if (listEquals(next, _available) && validSelection) return;
    _available = next;
    _invalidate();
    results.removeWhere((key, _) => !next.contains(key));
    if (!next.contains(selectedKey)) selectedKey = next.firstOrNull;
    if (next.isEmpty) enabled = false;
    notifyListeners();
  }

  Future<void> setEnabled(bool value) async {
    if (enabled == value || (value && _available.isEmpty)) return;
    _invalidate();
    enabled = value;
    if (value) showOnMap = true;
    notifyListeners();
    await ensureLoaded();
  }

  Future<void> select(String key) async {
    if (!_available.contains(key) || selectedKey == key) return;
    _invalidate();
    selectedKey = key;
    notifyListeners();
    await ensureLoaded();
  }

  Future<void> setShowOnMap(bool value) async {
    if (showOnMap == value) return;
    // A pending load can still populate this category's cache while hidden.
    showOnMap = value;
    notifyListeners();
    await ensureLoaded();
  }

  Future<void> ensureLoaded({bool retry = false}) async {
    final key = selectedKey;
    if (_disposed ||
        _suspended ||
        !showsPoints ||
        key == null ||
        !_available.contains(key) ||
        loading ||
        hasLoaded ||
        (error != null && !retry)) {
      return;
    }
    final revision = ++_revision;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final data = await load(key);
      if (!_isCurrent(revision, key)) return;
      results[key] = data;
    } catch (failure) {
      if (!_isCurrent(revision, key)) return;
      error = failure;
    } finally {
      if (_isCurrent(revision, key)) {
        loading = false;
        notifyListeners();
      }
    }
  }

  bool _isCurrent(int revision, String key) => !_disposed && revision == _revision && selectedKey == key && enabled;

  void _invalidate() {
    _revision++;
    loading = false;
    error = null;
  }

  void suspend() {
    if (_suspended) return;
    _suspended = true;
    _invalidate();
    notifyListeners();
  }

  Future<void> resume() async {
    if (_disposed) return;
    _suspended = false;
    await ensureLoaded();
  }

  @override
  void dispose() {
    _disposed = true;
    _invalidate();
    super.dispose();
  }
}
