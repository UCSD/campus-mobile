import 'dart:convert';
import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/core/providers/bottom_nav.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esrimap.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_fallback.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('a cached map disable reaches search fallback without constructing native map state', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    SharedPreferences.setMockInitialValues({
      'esri_map_runtime_controls': jsonEncode({'mapEnabled': false}),
    });
    const assetPath = 'assets/esri_map_assets/mapConfig.json';
    rootBundle.evict(assetPath);
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'flutter/assets',
      (_) async => ByteData.sublistView(
        utf8.encode(
          jsonEncode({
            'portals': <String, String>{},
            'serviceUrls': <String, String>{},
            'basemaps': {
              'defaultMap': {'label': 'Default', 'thumbnailAsset': '', 'baseLayers': <Object>[]},
            },
            'layers': <String, Object>{},
            'scenes': <String, Object>{},
            'features': {'aiSearch': false, 'scenes': false},
            'searchCategories': <Object>[],
          }),
        ),
      ),
    );
    addTearDown(() {
      rootBundle.evict(assetPath);
      tester.binding.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', null);
    });
    final client = MockClient((_) async => http.Response('', 503));
    addTearDown(client.close);
    final navigation = BottomNavigationBarProvider()..currentIndex = NavigatorConstants.MAP_TAB;
    addTearDown(navigation.dispose);
    await http.runWithClient(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: navigation,
          child: const MaterialApp(home: EsriMap()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(EsriMapFallback), findsOneWidget);
      expect(find.text('Map is currently unavailable. Search is still available below.'), findsOneWidget);
      expect(find.text('Search campus locations'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed, isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
