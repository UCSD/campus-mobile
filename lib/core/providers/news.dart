import 'package:campus_mobile_experimental/core/models/news.dart';
import 'package:campus_mobile_experimental/core/services/news.dart';
import 'package:flutter/material.dart';
import 'package:hive/hive.dart';

class NewsDataProvider extends ChangeNotifier {
  /// STATES
  bool _isLoading = false;
  String? _refreshingCardId;
  bool _modelInitialized = false;
  DateTime? _lastUpdated;
  String? _error;

  /// MODELS
  NewsModel _newsModels = NewsModel();

  /// SERVICES
  var _newsService = NewsService();

  /// The single apply step for both the cache path and the network path.
  /// An empty model is a valid applied model.
  void _applyModels(NewsModel model) {
    _newsModels = model;
    _modelInitialized = true;

    /// Re-derive the empty-state text on every apply; this also clears
    /// whatever error an earlier state left behind.
    _error = _newsModels.items.isEmpty ? 'No articles found.' : null;
  }

  Future<void> loadFromCache() async {
    if (_modelInitialized) return;

    try {
      final box = await Hive.openBox('NewsModel');
      final cachedJson = box.get('NewsModel') as String?;

      if (cachedJson == null || cachedJson.isEmpty) return;

      final cachedModels = newsModelFromJson(cachedJson);

      /// A fetch may have applied newer data while the box was opening;
      /// never let stale cache overwrite it.
      if (_modelInitialized) return;

      _applyModels(cachedModels);
      notifyListeners();
    } catch (e) {
      /// A cache miss or unreadable cache is not an error;
      /// the network fetch remains the source of truth.
      print('Failed to load news from cache: $e');
    }
  }

  Future<void> fetchNews() async {
    if (_isLoading) return;

    _isLoading = true;

    /// Only clear a visible error when nothing is displayed behind it.
    if (!_modelInitialized) _error = null;
    notifyListeners();

    String? cacheJson;
    try {
      if (await _newsService.fetchData()) {
        final fetchedModels = _newsService.newsModels;
        final newJson = newsModelToJson(fetchedModels);

        /// Skip the redundant apply and cache write if the fresh data
        /// matches what is already displayed.
        if (_modelInitialized && newJson == newsModelToJson(_newsModels)) {
          return;
        }

        /// Show fresh data immediately; persist to cache afterwards.
        /// An empty fetch must not clobber cached news or block the
        /// cache from applying afterwards.
        if (fetchedModels.items.isNotEmpty) {
          _applyModels(fetchedModels);
          _lastUpdated = DateTime.now();
          cacheJson = newJson;
        } else if (!_modelInitialized) {
          _error = 'No articles found.';
        }
      } else {
        /// Keep whatever is displayed; only surface an error when the card
        /// has nothing to show.
        if (!_modelInitialized) _error = _newsService.error;
      }
    } catch (e) {
      /// Never let an unexpected failure wedge the card in a loading state.
      if (!_modelInitialized) _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }

    /// A failed cache write must not discard the fresh UI update.
    if (cacheJson != null) {
      try {
        final box = await Hive.openBox('NewsModel');
        await box.put('NewsModel', cacheJson);
      } catch (_) {}
    }
  }

  Future<void> reload(String cardId) async {
    if (_isLoading || _refreshingCardId != null) return;

    _refreshingCardId = cardId;
    try {
      await fetchNews();
    } finally {
      _refreshingCardId = null;
      notifyListeners();
    }
  }

  /// SIMPLE GETTERS
  get isLoading => _isLoading;
  bool isRefreshing(String cardId) => _refreshingCardId == cardId;
  bool get hasData => _modelInitialized;
  get error => _error;
  get lastUpdated => _lastUpdated;
  NewsModel get newsModels => _newsModels;
}
