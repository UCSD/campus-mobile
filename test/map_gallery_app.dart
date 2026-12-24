import 'dart:async';
import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/providers/bottom_nav.dart';
import 'package:campus_mobile_experimental/core/services/esri_map_services/esrimap_config_service.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esrimap.dart';
import 'package:campus_mobile_experimental/ui/navigator/top.dart';
import 'package:flutter/material.dart';
import 'package:flutter_driver/driver_extension.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  enableMapGallery();
  enableFlutterDriverExtension(handler:captureMapGalleryState);
  WidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  await EsriMapConfigService.instance.fetch();
  runApp(ChangeNotifierProvider(create:(_)=>BottomNavigationBarProvider()..currentIndex=NavigatorConstants.MAP_TAB,child:const _GalleryApp()));
}
class _GalleryApp extends StatelessWidget {
  const _GalleryApp();
  @override Widget build(BuildContext context)=>ValueListenableBuilder<bool>(valueListenable:mapGalleryDark,builder:(context,dark,_)=>MaterialApp(debugShowCheckedModeBanner:false,theme:dark?campusMobileDarkTheme:campusMobileLightTheme,home:const _GalleryScreen(),builder:(context,child)=>ValueListenableBuilder<bool>(valueListenable:mapGalleryAccessible,builder:(context,accessible,_)=>MediaQuery(data:MediaQuery.of(context).copyWith(accessibleNavigation:accessible),child:SafeArea(top:false,bottom:true,child:child!)))));
}
class _GalleryScreen extends StatelessWidget {
  const _GalleryScreen();
  @override Widget build(BuildContext context) {
    final provider=Provider.of<BottomNavigationBarProvider>(context);
    final theme=Theme.of(context);
    return Scaffold(appBar:PreferredSize(preferredSize:const Size.fromHeight(50),child:CMAppBar(title:'CAMPUS MAP')),body:const EsriMap(),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: theme.bottomNavigationBarTheme.backgroundColor,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 8,
              spreadRadius: 2,
              offset: Offset(0, -2),
            ),
          ],
        ),
        height: 73,
        child: BottomNavigationBar(
          type: BottomNavigationBarType.fixed,
          currentIndex: provider.currentIndex,
          onTap: (index) {},
          items: [
            BottomNavigationBarItem(icon: _buildIcon(Icons.home, provider.currentIndex == 0, theme), label: 'HOME'),
            BottomNavigationBarItem(icon: _buildIcon(Icons.map, provider.currentIndex == 1, theme), label: 'MAP'),
            BottomNavigationBarItem(
              icon: _buildAIAssistantIcon(provider.currentIndex == NavigatorConstants.AI_ASSISTANT_TAB, theme),
              label: 'AI ASSISTANT',
            ),
            BottomNavigationBarItem(
              icon: _buildIcon(
                Icons.notifications,
                provider.currentIndex == NavigatorConstants.NOTIFICATIONS_TAB,
                theme,
              ),
              label: 'NOTIFICATIONS',
            ),
            BottomNavigationBarItem(
              icon: _buildIcon(Icons.person, provider.currentIndex == NavigatorConstants.PROFILE_TAB, theme, size: 38),
              label: 'PROFILE',
            ),
          ],
          showSelectedLabels: false,
          showUnselectedLabels: false,
          unselectedItemColor: theme.bottomNavigationBarTheme.unselectedItemColor,
          selectedItemColor: theme.bottomNavigationBarTheme.selectedItemColor,
          elevation: 4,
          selectedFontSize: 0,
          unselectedFontSize: 0,
          iconSize: 34,
        ),
      ),
    );
  }
  Widget _buildAIAssistantIcon(bool isSelected, ThemeData theme) {
    final iconAsset = isSelected
        ? 'assets/images/tgpt/center-icon2.png'
        : 'assets/images/tgpt/center-icon2-unselected.png';

    return Container(
      height: 34,
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: isSelected ? theme.listTileTheme.selectedColor : Colors.transparent,
        borderRadius: BorderRadius.circular(34),
      ),
      child: Image.asset(
        iconAsset,
        width: 34,
        height: 34,
        filterQuality: FilterQuality.high,
        color: isSelected
            ? theme.bottomNavigationBarTheme.selectedItemColor
            : theme.bottomNavigationBarTheme.unselectedItemColor,
      ),
    );
  }

  // Build bottom navigator icons
  Widget _buildIcon(IconData icon, bool isSelected, ThemeData theme, {double size = 34}) {
    return Container(
      height: 34,
      margin: EdgeInsets.only(top: size == 34 ? 4 : 2),
      padding: EdgeInsets.only(left: 16, right: 16, top: 0, bottom: 0),
      decoration: BoxDecoration(
        color: isSelected ? theme.listTileTheme.selectedColor : Colors.transparent,
        borderRadius: BorderRadius.circular(34),
      ),
      child: Icon(
        icon,
        size: size,
        color: isSelected
            ? theme.bottomNavigationBarTheme.selectedItemColor
            : theme.bottomNavigationBarTheme.unselectedItemColor,
      ),
    );
  }
}
