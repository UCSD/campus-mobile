import 'package:campus_mobile_experimental/core/models/notices.dart';
import 'package:campus_mobile_experimental/core/services/notices.dart';
import 'package:flutter/material.dart';
import 'package:hive/hive.dart';

class NoticesDataProvider extends ChangeNotifier {
  static const String cacheBoxName = 'NoticesModel';
  static const String cacheKey = 'NoticesModel';

  /// STATES
  bool _isLoading = false;
  bool _modelInitialized = false;
  DateTime? _lastUpdated;
  String? _error;

  /// MODELS
  List<NoticesModel> _noticesModel = [];

  /// SERVICES
  final _noticesService = NoticesService();

  /// The single apply step for both the cache path and the network path.
  /// An empty list is a valid applied model: it means "show no banner".
  void _applyNotices(List<NoticesModel> models) {
    _noticesModel = models;
    _modelInitialized = true;
    _error = null;
  }

  Future<void> loadFromCache() async {
    if (_modelInitialized) return;

    try {
      final box = await Hive.openBox(cacheBoxName);
      final cachedJson = box.get(cacheKey) as String?;

      if (cachedJson == null || cachedJson.isEmpty) return;

      final cachedModels = noticesModelFromJson(cachedJson);

      /// A fetch may have applied newer data while the box was opening;
      /// never let stale cache overwrite it.
      if (_modelInitialized) return;

      _applyNotices(cachedModels);
      notifyListeners();
    } catch (e) {
      /// A cache miss or unreadable cache is not an error;
      /// the network fetch remains the source of truth.
      print('Failed to load notices from cache: $e');
    }
  }

  Future<void> fetchNotices() async {
    if (_isLoading) return;

    _isLoading = true;

    /// Only clear a visible error when nothing is displayed behind it.
    if (!_modelInitialized) _error = null;
    notifyListeners();

    String? cacheJson;
    try {
      if (await _noticesService.fetchData()) {
        final fetchedModels = _noticesService.noticesModel;
        final newJson = noticesModelToJson(fetchedModels);

        /// Skip the redundant apply and cache write if the fresh data
        /// matches what is already displayed.
        if (_modelInitialized && newJson == noticesModelToJson(_noticesModel)) {
          return;
        }

        /// Notices follow the API exactly, so an empty response is how a
        /// banner is retired: it is applied and cached like any other result.
        _applyNotices(fetchedModels);
        _lastUpdated = DateTime.now();
        cacheJson = newJson;
      } else {
        /// Keep whatever is displayed; only surface an error when the
        /// banner has nothing to show.
        if (!_modelInitialized) _error = _noticesService.error;
      }
    } catch (e) {
      /// Never let an unexpected failure wedge the banner in a loading state.
      if (!_modelInitialized) _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }

    /// A failed cache write must not discard the fresh UI update.
    if (cacheJson != null) {
      try {
        final box = await Hive.openBox(cacheBoxName);
        await box.put(cacheKey, cacheJson);
      } catch (_) {}
    }
  }

  /// SIMPLE GETTERS
  get isLoading => _isLoading;
  bool get hasData => _modelInitialized;
  get error => _error;
  get lastUpdated => _lastUpdated;
  List<NoticesModel> get noticesModel => _noticesModel;
}
