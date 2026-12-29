import 'dart:math' as Math;

import 'package:campus_mobile_experimental/core/models/location.dart';
import 'package:campus_mobile_experimental/core/models/shuttle_arrival.dart';
import 'package:campus_mobile_experimental/core/models/shuttle_stop.dart';
import 'package:campus_mobile_experimental/core/providers/user.dart';
import 'package:campus_mobile_experimental/core/services/shuttle.dart';
import 'package:campus_mobile_experimental/core/utils/districts.dart';
import 'package:flutter/material.dart';

class ShuttleDataProvider extends ChangeNotifier {
  /// STATES
  bool _isLoading = false;
  String? _error;
  double closestDistance = 10000000;
  Map<int, List<ArrivingShuttle>> arrivalsToRender = {};
  Coordinates? _userCoords;

  /// MODELS
  ShuttleStopModel? _closestStop;
  Map<int, ShuttleStopModel>? fetchedStops;

  /// PROVIDERS
  UserDataProvider? userDataProvider;

  /// SERVICES
  var _shuttleService = ShuttleService();

  void fetchStops(bool reloading) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    /// create new map of shuttles/stops to display
    Map<int, ShuttleStopModel> newMapOfStops = <int, ShuttleStopModel>{};
    if (await _shuttleService.fetchData()) {
      _shuttleService.data.sort((a, b) => (a.name).compareTo(b.name));

      for (ShuttleStopModel model in _shuttleService.data) {
        newMapOfStops[model.id] = model;
      }
      fetchedStops = newMapOfStops;

      await loadCampusDistricts();

      /// if the user is logged in we want to sync the order of parking lots amongst all devices
      if (userDataProvider != null && !reloading) reorderStops(userDataProvider!.userProfileModel.selectedStops);

      // get closest stop to current user
      await calculateClosestStop();
      await getArrivalInformation();
    }
    _isLoading = false;
    notifyListeners();
  }

  // TODO: unused function. If needed, rewrite w/ proper nullability - December 2025
  // List<ShuttleStopModel?> makeOrderedList(List<int?>? order) {
  //   if (order == null) {
  //     return [];
  //   }
  //
  //   ///create an empty list that will be returned
  //   List<ShuttleStopModel?> orderedListOfStops = [];
  //
  //   /// remove lots as we add them to the ordered list
  //   for (int? stopID in order) {
  //     orderedListOfStops.add(fetchedStops![stopID]);
  //   }
  //   return orderedListOfStops;
  // }

  void reorderStops(List<int?>? order) {
    /// update userProfileModel with selectedStops
    userDataProvider!.userProfileModel.selectedStops = order;
    if (userDataProvider!.isLoggedIn) {
      /// post updated userProfileModel for logged-in users
      userDataProvider!.postUserProfile(userDataProvider!.userProfileModel);
    }
    notifyListeners();
  }

  Future<void> addStop(int stopID) async {
    if (!userDataProvider!.userProfileModel.selectedStops!.contains(stopID)) {
      userDataProvider!.userProfileModel.selectedStops!.add(stopID);
      // update userprofilemodel locally and in database after a stop is added
      userDataProvider!.postUserProfile(userDataProvider!.userProfileModel);
      arrivalsToRender[stopID] = await fetchArrivalInformation(stopID);
    }
    notifyListeners();
  }

  Future<void> removeStop(int? stopID) async {
    if (userDataProvider!.userProfileModel.selectedStops!.contains(stopID)) {
      userDataProvider!.userProfileModel.selectedStops!.remove(stopID);
      // update userprofilemodel locally and in database after a stop is removed
      userDataProvider!.postUserProfile(userDataProvider!.userProfileModel);
    }
    notifyListeners();
  }

  Future<void> calculateClosestStop() async {
    // make sure we have users location before we do any calculations
    final bool hasCoordsObject = _userCoords != null;
    final bool hasLongitude = _userCoords?.lon != null;
    final bool hasLatitude = _userCoords?.lat != null;
    if (!hasCoordsObject || !hasLongitude || !hasLatitude) return;

    for (ShuttleStopModel shuttleStop in _shuttleService.data) {
      double stopLat = shuttleStop.lat, stopLong = shuttleStop.lon;
      final double distanceToStop = getHaversineDistance(_userCoords!.lat, _userCoords!.lon, stopLat, stopLong);
      final bool isCloser = distanceToStop < closestDistance;
      if (isCloser) {
        closestDistance = getHaversineDistance(_userCoords!.lat, _userCoords!.lon, stopLat, stopLong);
        _closestStop = shuttleStop;
      }
    }
    notifyListeners();
  }

  double getHaversineDistance(lat1, lon1, double lat2, double lon2) {
    var r = 6371; // Radius of the earth in km
    var dLat = deg2rad(lat2 - lat1)!; // deg2rad below
    var dLon = deg2rad(lon2 - lon1)!;
    var a =
        Math.sin(dLat / 2) * Math.sin(dLat / 2) +
        Math.cos(deg2rad(lat1)!) * Math.cos(deg2rad(lat2)!) * Math.sin(dLon / 2) * Math.sin(dLon / 2);
    var c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
    var d = r * c; // Distance in km
    return d;
  }

  Future<void> getArrivalInformation() async {
    if (_closestStop != null) arrivalsToRender[_closestStop!.id] = await fetchArrivalInformation(_closestStop!.id);

    for (ShuttleStopModel stop in stopsToRender) {
      arrivalsToRender[stop.id] = await fetchArrivalInformation(stop.id);
    }
    notifyListeners();
  }

  Future<List<ArrivingShuttle>> fetchArrivalInformation(int stopID) async {
    List<ArrivingShuttle> output = await _shuttleService.getArrivingInformation(stopID);
    output.sort((a, b) => a.secondsToArrival.compareTo(b.secondsToArrival));
    return output;
  }

  /// SIMPLE SETTERS
  set userCoords(Coordinates value) {
    _userCoords = value;
  }

  double? deg2rad(deg) => deg * (Math.pi / 180);

  /// SIMPLE GETTERS
  get isLoading => _isLoading;
  get error => _error;
  ShuttleStopModel? get closestStop => _closestStop;
  List<ShuttleStopModel> get stopsToRender {
    var stopsToRenderList = <ShuttleStopModel>[];
    final bool hasStops = fetchedStops != null;
    final bool hasSelectedStops = userDataProvider?.userProfileModel.selectedStops != null;
    if (hasStops && hasSelectedStops) {
      for (var i = 0; i < userDataProvider!.userProfileModel.selectedStops!.length; i++) {
        int stopID = userDataProvider!.userProfileModel.selectedStops![i]!;
        if (fetchedStops![stopID] != null) stopsToRenderList.add(fetchedStops![stopID]!);
      }
    }
    return stopsToRenderList;
  }

  Map<int, ShuttleStopModel> get stopsNotSelected {
    if (fetchedStops == null) return <int, ShuttleStopModel>{};
    var output = new Map<int, ShuttleStopModel>.from(fetchedStops!);
    for (ShuttleStopModel? stop in stopsToRender) {
      output.remove(stop!.id);
    }
    return output;
  }

  Map<String, List<ShuttleStopModel>> stopsNotSelectedByDistrict({String query = ''}) {
    query = query.trim().toLowerCase();
    final stops = stopsNotSelected.values.where((stop) => stop.name.toLowerCase().contains(query)).toList();
    final lat = _userCoords?.lat;
    final lon = _userCoords?.lon;
    final distances = {
      if (lat != null && lon != null)
        for (final stop in stops) stop.id: getHaversineDistance(lat, lon, stop.lat, stop.lon),
    };
    stops.sort((a, b) {
      if (distances.isNotEmpty) {
        final comparison = distances[a.id]!.compareTo(distances[b.id]!);
        if (comparison != 0) return comparison;
      }
      return a.name.compareTo(b.name);
    });

    final Map<String, List<ShuttleStopModel>> districtMap = {};
    for (final model in stops) {
      final district = districtForLocation(model.lat, model.lon);
      districtMap.putIfAbsent(district, () => []).add(model);
    }
    // Insertion order ranks districts by their nearest matching stop.
    if (distances.isNotEmpty) return districtMap;

    final sortedKeys = districtMap.keys.toList()
      ..sort((a, b) {
        if (a == 'Other') return 1;
        if (b == 'Other') return -1;
        return a.compareTo(b);
      });
    return {for (var key in sortedKeys) key: districtMap[key]!};
  }
}
