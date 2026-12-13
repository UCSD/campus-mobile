import 'dart:math';
import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/core/models/dining.dart';
import 'package:campus_mobile_experimental/core/models/location.dart';
import 'package:campus_mobile_experimental/core/services/dining.dart';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:flutter/material.dart';

enum Meal { breakfast, lunch, dinner }

class DiningDataProvider extends ChangeNotifier {
  // Set all filter types to true by default
  DiningDataProvider() {
    DiningConstants.PAYMENT_FILTER_TYPES.forEach((type) => _diningFilterTypeStates[type] = true);
  }

  /// STATES
  bool _isLoading = false;
  DateTime? _lastUpdated;
  String? _error;
  Coordinates? _coordinates;
  Meal mealTime = Meal.breakfast;
  // Contains the state of each filter type (true = on, false = off)
  Map<String, bool> _diningFilterTypeStates = {};

  /// MODELS
  Map<String, DiningModel> _diningModels = {}; // Source of truth
  Map<String, DiningModel> _filteredDiningModels = {}; // Used for displaying filtered results

  /// SERVICES
  var _diningService = DiningService();

  void fetchDiningLocations() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    Map<String, DiningModel> mapOfDiningLocations = {};

    if (await _diningService.fetchData()) {
      for (DiningModel model in _diningService.data) {
        _fixImageUrls(model);
        mapOfDiningLocations[model.name] = model;
      }
      _diningModels = mapOfDiningLocations;
      populateDistances();
      _lastUpdated = DateTime.now();
      // Apply filters after fetching new data
      // a.k.a. "feed" _filteredDiningModels
      _updateFilteredDiningModels();
    } else {
      _error = _diningService.error;
    }

    _isLoading = false;
    notifyListeners();
  }

  /// This function "feeds" the desired dining models
  /// into ```_filteredDiningModels```, based on the filters that are on,
  /// and using ```diningModels``` as the source of truth - since
  /// ```diningModels``` contains ALL dining locations from the Dining API.
  void _updateFilteredDiningModels() {
    _filteredDiningModels = {
      // For each diningModel in diningModels,
      for (var diningModel in diningModels)
        // If its paymentFilterTypes contains any type that is toggled on,
        if (diningModel.paymentFilterTypes
            .split(',')
            .map((type) => type.trim())
            .any((type) => _diningFilterTypeStates[type] == true))
          // Add it to _filteredDiningModels as a key-value pair
          // Key: diningModel.name, Value: the whole diningModel
          diningModel.name: diningModel,
    };
  }

  /// This function toggles the state of a filter type (on/off)
  /// and notifies listeners to update _filteredDiningModels and,
  /// consequently, the UI.
  void toggleFilterType(String type) {
    _diningFilterTypeStates[type] = !_diningFilterTypeStates[type]!;
    _updateFilteredDiningModels();
    notifyListeners();
  }

  void _fixImageUrls(DiningModel model) {
    if (model.images != null) {
      for (var img in model.images!) {
        img.small = img.small?.replaceAll('http://hdh-web.ucsd.edu/images', '');
        img.large = img.large?.replaceAll('http://hdh-web.ucsd.edu/images', '');
      }
    }
  }

  List<DiningModel> reorderLocations() {
    if (_coordinates == null) return _diningModels.values.toList();
    List<DiningModel> orderedListOfLots = _diningModels.values.toList();
    orderedListOfLots.sort(compareDiningByDistance);
    return orderedListOfLots;
  }

  void populateDistances() {
    final userLat = _coordinates?.lat;
    final userLon = _coordinates?.lon;
    for (final model in _diningModels.values) {
      final Coordinates? coordinates = model.coordinates;
      if (coordinates == null || !coordinates.isUsable) {
        // MA-772: the dining API returns a few locations with no coords, null
        // lat/lon, or the 0.0/0.0 sentinel. Surface them in debug builds so a
        // future data gap stays visible instead of silently unranked.
        if (kDebugMode) {
          debugPrint(
            'DiningDataProvider: unusable coordinates for "${model.name}" '
            '(id: ${model.id}, lat: ${coordinates?.lat}, lon: ${coordinates?.lon}).',
          );
        }
        model.distance = null;
        continue;
      }
      model.distance = userLat != null && userLon != null
          ? calculateDistance(userLat, userLon, coordinates.lat!, coordinates.lon!).toDouble()
          : null;
    }
  }

  num calculateDistance(double lat1, double lng1, double lat2, double lng2) {
    var p = 0.017453292519943295;
    var c = cos;
    var a = 0.5 - c((lat2 - lat1) * p) / 2 + c(lat1 * p) * c(lat2 * p) * (1 - c((lng2 - lng1) * p)) / 2;
    return 12742 * asin(sqrt(a)) * 0.621371;
  }

  /// SIMPLE SETTERS
  /// This setter is only used in provider to supply an updated Coordinates object
  set coordinates(Coordinates value) => _coordinates = value;

  /// RETURNS A List<diningModels> sorted by distance
  List<DiningModel> get diningModels {
    /// check if we have a coordinates object
    if (_coordinates != null) return reorderLocations();
    return _diningModels.values.toList();
  }

  /// RETURNS A List<diningModels> filtered by the selected filter types
  List<DiningModel> get filteredDiningModels {
    // If all or no filters are selected, show no restaurnats
    final bool noFiltersSelected = !_diningFilterTypeStates.values.contains(true);
    if (noFiltersSelected) return [];

    //If all filters are selected, show every restaurants (the source of truth)
    final bool allFiltersSelected = _diningFilterTypeStates.values.every((f) => f);
    if (allFiltersSelected) return diningModels;
    // Else, return the updated filtered list
    return _filteredDiningModels.values.toList();
  }

  /// SIMPLE GETTERS
  get isLoading => _isLoading;
  get error => _error;
  get lastUpdated => _lastUpdated;
  // Used in dining_filter_view.dart to show the "on/off" state of each filter type's UI.
  Map<String, bool> get diningFilterTypeStates => _diningFilterTypeStates;
}

/// Orders dining locations by distance from the user.
///
/// Locations without usable coordinates carry a null distance, and the previous
/// comparator reported them as "equal" to every ranked location. That made the
/// ordering non-transitive, so those entries could shuffle between rebuilds.
/// They now sort last, with the name as a stable tie-breaker.
int compareDiningByDistance(DiningModel a, DiningModel b) {
  final double? aDistance = a.distance;
  final double? bDistance = b.distance;
  if (aDistance != null && bDistance != null) {
    final int byDistance = aDistance.compareTo(bDistance);
    return byDistance != 0 ? byDistance : a.name.compareTo(b.name);
  }
  if (aDistance == null && bDistance == null) return a.name.compareTo(b.name);
  return aDistance == null ? 1 : -1;
}
