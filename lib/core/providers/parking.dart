import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/core/models/parking.dart';
import 'package:campus_mobile_experimental/core/models/spot_types.dart';
import 'package:campus_mobile_experimental/core/providers/user.dart';
import 'package:campus_mobile_experimental/core/services/parking.dart';
import 'package:campus_mobile_experimental/core/services/spot_types.dart';
import 'package:flutter/foundation.dart';

class ParkingDataProvider extends ChangeNotifier {
  /// STATES
  bool _isLoading = false;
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

  /// Whether data has loaded at least once, and the login state it loaded with
  bool _hasLoaded = false, _isFetching = false;
  bool? _lastLoggedIn;

  /// Called whenever [UserDataProvider] changes, which includes every time a
  /// selection is saved. Only goes to the network on first load or when the
  /// user logs in or out; otherwise it just re-reads selections from the
  /// profile, so toggles show up instantly with no spinner.
  void onUserDataChanged(UserDataProvider userDataProvider) {
    _userDataProvider = userDataProvider;
    final bool loggedIn = userDataProvider.isLoggedIn;
    final bool loginChanged = _lastLoggedIn != null && _lastLoggedIn != loggedIn;
    _lastLoggedIn = loggedIn;

    if (!_hasLoaded) {
      fetchParkingData();
    } else if (loginChanged) {
      fetchParkingData(silent: true);
    } else if (_applySelections()) {
      notifyListeners();
    }
  }

  /// Fetches lot availability and spot types. With [silent], the card keeps
  /// showing the current data (no spinner) while new data loads.
  Future<void> fetchParkingData({bool silent = false}) async {
    if (_isFetching) return;
    _isFetching = true;
    final bool showSpinner = !silent || !_hasLoaded;
    if (showSpinner) {
      _isLoading = true;
      _error = null;
      notifyListeners();
    }

    String? error;
    if (await _parkingService.fetchParkingLotData()) {
      _parkingModels = {for (ParkingModel model in _parkingService.data!) model.locationName: model};
    } else {
      // TODO: determine what error to show to the user - December 2025
      error = _parkingService.error;
    }

    if (await _spotTypesService.fetchSpotTypesData()) {
      _spotTypeModel = _spotTypesService.spotTypeModel;
      _spotTypeMap = {for (Spot spot in _spotTypeModel.spots!) spot.spotKey: spot};
    } else {
      error ??= _spotTypesService.error;
    }

    _applySelections();
    _error = error;
    _hasLoaded = error == null;
    _lastUpdated = DateTime.now();
    _isLoading = _isFetching = false;
    notifyListeners();
  }

  /// Rebuilds lot and spot selections from the user profile (or the defaults
  /// if nothing is saved), dropping lots and spots the API no longer has.
  /// Returns true if anything changed.
  bool _applySelections() {
    final profile = _userDataProvider.userProfileModel;
    final oldLots = _parkingViewState, oldSpots = _selectedSpotTypesState;

    final lots = _parkingService.data;
    if (lots != null) {
      final saved = profile.selectedParkingLots;
      final hasSaved = saved != null && saved.isNotEmpty;
      _parkingViewState = {
        for (ParkingModel model in lots)
          model.locationName: hasSaved
              ? saved[model.locationName] == true
              : ParkingDefaults.DEFAULT_LOTS.contains(model.locationId),
      };
      selectedLots = _parkingViewState.values.where((on) => on).length;
    }

    final spots = _spotTypeModel.spots;
    if (spots != null) {
      final saved = profile.selectedParkingSpots;
      final hasSaved = saved != null && saved.isNotEmpty;
      _selectedSpotTypesState = {
        for (Spot spot in spots)
          spot.spotKey: hasSaved ? saved[spot.spotKey] == true : ParkingDefaults.DEFAULT_SPOTS.contains(spot.spotKey),
      };
      selectedSpots = _selectedSpotTypesState.values.where((on) => on).length;
    }

    return !mapEquals(oldLots, _parkingViewState) || !mapEquals(oldSpots, _selectedSpotTypesState);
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
      _userDataProvider.userProfileModel.selectedParkingLots = Map<String, bool>.from(_parkingViewState);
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
      _userDataProvider.userProfileModel.selectedParkingSpots = Map<String, bool>.from(_selectedSpotTypesState);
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
  get error => _error;
  get lastUpdated => _lastUpdated;
  Map<String, bool> get spotTypesState => _selectedSpotTypesState;
  Map<String, bool> get parkingViewState => _parkingViewState;
  Map<String, Spot> get spotTypeMap => _spotTypeMap;
  SpotTypeModel? get spotTypeModel => _spotTypeModel;

  /// RETURNS A List<ParkingModels> IN THE CORRECT ORDER
  List<ParkingModel> get parkingModels => _parkingModels.values.toList();
}
