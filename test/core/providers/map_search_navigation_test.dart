import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/core/providers/bottom_nav.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('external search opens Map and waits for the active screen to be ready', () {
    final navigation = BottomNavigationBarProvider();
    navigation.searchMap('  Geisel Library  ');
    expect(navigation.currentIndex, NavigatorConstants.MAP_TAB);
    expect(navigation.takeMapSearch(ready: false), isNull);
    navigation.currentIndex = NavigatorConstants.PROFILE_TAB;
    expect(navigation.takeMapSearch(ready: true), isNull);
    navigation.currentIndex = NavigatorConstants.MAP_TAB;
    expect(navigation.takeMapSearch(ready: true), 'Geisel Library');
    expect(navigation.takeMapSearch(ready: true), isNull);
  });

  test('latest request wins and repeated searches remain possible', () {
    final navigation = BottomNavigationBarProvider();
    navigation.searchMap('Old query');
    navigation.searchMap('New query');
    expect(navigation.takeMapSearch(ready: true), 'New query');
    navigation.searchMap('New query');
    expect(navigation.takeMapSearch(ready: true), 'New query');
  });

  test('empty web-card queries do not change tabs or replace a pending request', () {
    final navigation = BottomNavigationBarProvider();
    navigation.searchMap(' ');
    expect(navigation.currentIndex, NavigatorConstants.HOME_TAB);
    navigation.searchMap('Geisel');
    navigation.searchMap(' ');
    expect(navigation.takeMapSearch(ready: true), 'Geisel');
  });
}
