import 'package:flutter/material.dart';
import 'package:campus_mobile_experimental/app_constants.dart';

class BottomNavigationBarProvider with ChangeNotifier {
  var _currentIndex = 0;
  String? _mapSearchQuery;

  void searchMap(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    _mapSearchQuery = trimmed;
    currentIndex = NavigatorConstants.MAP_TAB;
  }

  String? takeMapSearch({required bool ready}) {
    if (!ready || currentIndex != NavigatorConstants.MAP_TAB) return null;
    final query = _mapSearchQuery;
    _mapSearchQuery = null;
    return query;
  }

  /// SIMPLE SETTERS
  set currentIndex(int index) {
    _currentIndex = index;
    notifyListeners();
  }

  /// SIMPLE GETTERS
  int get currentIndex => _currentIndex;
}
