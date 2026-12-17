import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/core/models/parking.dart';
import 'package:campus_mobile_experimental/core/models/spot_types.dart';
import 'package:campus_mobile_experimental/core/providers/user.dart';
import 'package:campus_mobile_experimental/core/services/parking.dart';
import 'package:campus_mobile_experimental/core/services/spot_types.dart';
import 'package:flutter/material.dart';

class ParkingDataProvider extends ChangeNotifier {
  /// STATES
  bool _isLoading = false;
  bool _isFetching = false;
  bool _refreshFailed = false;
  DateTime? _lastUpdated;
  String? _error;
  int selectedLots = 0, selectedSpots = 0;
  static const MAX_SELECTED_LOTS = 10;
  static const MAX_SELECTED_SPOTS = 3;
  Map<String, bool> _parkingViewState = {};
  Map<String, bool> _selectedSpotTypesState = {};
  Map<String, Spot> _spotTypeMap = {};

  /// MODELS
  late Map<String, ParkingModel> _parkingModels = {};
  late SpotTypeModel _spotTypeModel = SpotTypeModel();

  /// PROVIDERS
  late UserDataProvider _userDataProvider;

  /// SERVICES
  var _parkingService = ParkingService();
  var _spotTypesService = SpotTypesService();

  Future<void> fetchParkingData() async {
    if (_isFetching) return;
    _isFetching = true;
    _isLoading = true;
    _error = null;
    selectedSpots = selectedLots = 0;
    notifyListeners();

    try {
      await _loadParkingLots(resetSelection: true);
      await _loadSpotTypes();
    } finally {
      _isFetching = false;
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Refreshes occupancy only. The card's 90 second timer uses this so a
  /// poll can never reset the user's lot or spot selections.
  Future<void> refreshParkingLots({bool silent = false}) async {
    if (_isFetching) return;
    _isFetching = true;
    try {
      if (!silent) {
        _isLoading = true;
        _error = null;
        notifyListeners();
      }
      await _loadParkingLots(resetSelection: false, silent: silent);
    } finally {
      _isFetching = false;
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _loadParkingLots({required bool resetSelection, bool silent = false}) async {
    if (!await _parkingService.fetchParkingLotData()) {
      _refreshFailed = true;
      if (!silent) _error = _parkingService.error;
      return;
    }

    final models = _parkingService.data ?? const <ParkingModel>[];
    final freshModels = <String, ParkingModel>{for (final model in models) model.locationName: model};

    if (resetSelection || _lastUpdated == null) {
      _parkingViewState = _selectionFor(models);
      selectedLots = _parkingViewState.values.where((selected) => selected).length;
    } else {
      // Keep what the user picked, add newly supported lots unselected, and
      // drop lots the API no longer returns.
      _parkingViewState.removeWhere((name, _) => !freshModels.containsKey(name));
      for (final name in freshModels.keys) {
        _parkingViewState.putIfAbsent(name, () => false);
      }
      selectedLots = _parkingViewState.values.where((selected) => selected).length;
    }

    _parkingModels = freshModels;
    _lastUpdated = DateTime.now();
    _refreshFailed = false;
    if (silent) _error = _spotTypesService.error;
  }

  Map<String, bool> _selectionFor(List<ParkingModel> models) {
    final storedSelection = _userDataProvider.userProfileModel.selectedParkingLots;
    final hasStoredSelection = storedSelection != null && storedSelection.isNotEmpty;
    return <String, bool>{
      for (final model in models)
        model.locationName: hasStoredSelection
            ? (storedSelection[model.locationName] ?? false)
            : ParkingDefaults.DEFAULT_LOTS.contains(model.locationId),
    };
  }

  Future<void> _loadSpotTypes() async {
    if (!await _spotTypesService.fetchSpotTypesData()) {
      _error = _spotTypesService.error;
      return;
    }

    _spotTypeModel = _spotTypesService.spotTypeModel;
    _spotTypeMap = <String, Spot>{for (final spot in _spotTypeModel.spots!) spot.spotKey: spot};

    final storedSelection = _userDataProvider.userProfileModel.selectedParkingSpots;
    if (storedSelection != null && storedSelection.isNotEmpty) {
      _selectedSpotTypesState = Map<String, bool>.from(storedSelection);
    } else {
      _selectedSpotTypesState = <String, bool>{
        for (final spot in _spotTypeModel.spots!) spot.spotKey: ParkingDefaults.DEFAULT_SPOTS.contains(spot.spotKey),
      };
    }

    /// this block of code is to ensure we remove any unsupported spot types
    _selectedSpotTypesState = <String, bool>{
      for (final spot in _spotTypeModel.spots!) spot.spotKey: _selectedSpotTypesState[spot.spotKey] ?? false,
    };
    selectedSpots = _selectedSpotTypesState.values.where((selected) => selected).length;
  }

  // add or remove location availability display from card based on user selection, Limit to MAX_SELECTED
  void toggleLot(String location, int numSelected) {
    try {
      selectedLots = numSelected;

      if (selectedLots < MAX_SELECTED_LOTS) {
        _parkingViewState[location] = !_parkingViewState[location]!;
        _parkingViewState[location]! ? selectedLots++ : selectedLots--;
      } else {
        // Prevent selection if at max limit, but allow deselection
        if (_parkingViewState[location]!) {
          selectedLots--;
          _parkingViewState[location] = !_parkingViewState[location]!;
        }
      }

      // Update user profile with selected lots
      _userDataProvider.userProfileModel.selectedParkingLots = _parkingViewState;
      _userDataProvider.postUserProfile(_userDataProvider.userProfileModel);

      // Notify listeners immediately
      notifyListeners();

      // Schedule an additional notification to ensure UI is updated
      Future.microtask(() => notifyListeners());
    } catch (e) {
      print("Error toggling lot selection for $location: $e");
      // If there was an error, ensure we revert to a consistent state
      notifyListeners();
    }
  }

  void toggleSpotSelection(String spotKey, int spotsSelected) {
    try {
      selectedSpots = spotsSelected;
      bool originalState = _selectedSpotTypesState[spotKey]!;

      if (selectedSpots < MAX_SELECTED_SPOTS) {
        _selectedSpotTypesState[spotKey] = !_selectedSpotTypesState[spotKey]!;
        _selectedSpotTypesState[spotKey]! ? selectedSpots++ : selectedSpots--;
      } else {
        // Prevent selection if at max limit, but allow deselection
        if (_selectedSpotTypesState[spotKey]!) {
          selectedSpots--;
          _selectedSpotTypesState[spotKey] = !_selectedSpotTypesState[spotKey]!;
        }
      }

      // Update user profile with selected spots
      _userDataProvider.userProfileModel.selectedParkingSpots = _selectedSpotTypesState;
      _userDataProvider.postUserProfile(_userDataProvider.userProfileModel);

      // Notify listeners immediately
      notifyListeners();

      // Schedule an additional notification to ensure UI is updated
      Future.microtask(() => notifyListeners());
    } catch (e) {
      print("Error toggling spot selection for $spotKey: $e");
      // If there was an error, ensure we revert to a consistent state
      notifyListeners();
    }
  }

  // TODO: rewrite and optimize this! - December 2025
  /// Returns the total number of spots open at a given location
  /// does not filter based on spot type
  Map<String, num> getApproxNumOfOpenSpots(String locationId) {
    Map<String, num> totalAndOpenSpots = {"Open": 0, "Total": 0};
    if (_parkingModels[locationId] != null) {
      for (dynamic spot in _parkingModels[locationId]!.availability.keys) {
        final bool hasOpenData = _parkingModels[locationId]!.availability[spot]['Open'] != null;
        final bool openDataNotEmpty = _parkingModels[locationId]!.availability[spot]['Open'] != "";
        if (hasOpenData && openDataNotEmpty) {
          totalAndOpenSpots["Open"] =
              totalAndOpenSpots["Open"]! +
              (_parkingModels[locationId]!.availability[spot]['Open'] is String
                  ? int.parse(_parkingModels[locationId]!.availability[spot]['Open'])
                  : _parkingModels[locationId]!.availability[spot]['Open']);
        }

        final bool hasTotalData = _parkingModels[locationId]!.availability[spot]['Total'] != null;
        final bool totalDataNotEmpty = _parkingModels[locationId]!.availability[spot]['Total'] != "";
        if (hasTotalData && totalDataNotEmpty) {
          totalAndOpenSpots["Total"] =
              totalAndOpenSpots["Total"]! +
              (_parkingModels[locationId]!.availability[spot]['Total'] is String
                  ? int.parse(_parkingModels[locationId]!.availability[spot]['Total'])
                  : _parkingModels[locationId]!.availability[spot]['Total']);
        }
      }
    }
    return totalAndOpenSpots;
  }

  Map<String, List<ParkingModel>> getStructuresByNeighborhood() {
    final groups = <String, List<ParkingModel>>{};
    for (final model in parkingModels) {
      if (!model.isStructure) continue;
      final neighborhood = model.neighborhood.trim();
      groups.putIfAbsent(neighborhood.isEmpty ? 'Other' : neighborhood, () => []).add(model);
    }
    final neighborhoods = groups.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return {
      for (final neighborhood in neighborhoods)
        neighborhood: groups[neighborhood]!
          ..sort((a, b) => a.locationName.toLowerCase().compareTo(b.locationName.toLowerCase())),
    };
  }

  Map<String, List<String>> getParkingMap() {
    Map<String, List<String>> parkingMap = {};
    List<String> neighborhoodsToSort = [];
    for (ParkingModel model in _parkingService.data!) {
      neighborhoodsToSort.add(model.neighborhood);
    }
    neighborhoodsToSort.sort();
    for (String neighborhood in neighborhoodsToSort) {
      List<String> val = [];
      parkingMap[neighborhood] = val;
    }

    for (ParkingModel model in _parkingService.data!) {
      parkingMap[model.neighborhood]!.add(model.locationName);
    }
    return parkingMap;
  }

  List<String> getStructures() {
    List<String> structureMap = [];
    for (ParkingModel model in _parkingService.data!) {
      if (model.isStructure) structureMap.add(model.locationName);
    }
    return structureMap;
  }

  List<String> getLots() {
    List<String> lotMap = [];
    for (ParkingModel model in _parkingService.data!) {
      if (model.isStructure == false) lotMap.add(model.locationName);
    }
    return lotMap;
  }

  /// SIMPLE SETTERS
  /// This setter is only used in provider to supply and updated UserDataProvider object
  set userDataProvider(UserDataProvider value) => _userDataProvider = value;

  ///SIMPLE GETTERS
  get isLoading => _isLoading;
  get refreshFailed => _refreshFailed;
  get error => _error;
  get lastUpdated => _lastUpdated;
  Map<String, bool> get spotTypesState => _selectedSpotTypesState;
  Map<String, bool> get parkingViewState => _parkingViewState;
  Map<String, Spot> get spotTypeMap => _spotTypeMap;
  SpotTypeModel? get spotTypeModel => _spotTypeModel;

  /// RETURNS A List<ParkingModels> IN THE CORRECT ORDER
  List<ParkingModel> get parkingModels => _parkingModels.values.toList();
}
