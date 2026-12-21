import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_router.dart' as campus_router;
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/models/shuttle_stop.dart';
import 'package:campus_mobile_experimental/core/providers/shuttle.dart';
import 'package:campus_mobile_experimental/core/providers/user.dart';
import 'package:campus_mobile_experimental/core/utils/districts.dart';
import 'package:campus_mobile_experimental/ui/common/container_view.dart';
import 'package:campus_mobile_experimental/ui/navigator/top.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadCampusDistricts);

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('${mode.name}: returning from shuttle routes restores the home logo', (tester) async {
      final user = UserDataProvider();
      final shuttle = ShuttleDataProvider()
        ..userDataProvider = user
        ..fetchedStops = {1: ShuttleStopModel(id: 1, name: 'Muir West', lat: 32.8783, lon: -117.2409)};
      final appBar = CustomAppBar();
      final homeRefresh = ValueNotifier(0);
      addTearDown(user.dispose);
      addTearDown(shuttle.dispose);
      addTearDown(appBar.dispose);
      addTearDown(homeRefresh.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ShuttleDataProvider>.value(value: shuttle),
            ChangeNotifierProvider<CustomAppBar>.value(value: appBar),
          ],
          child: MaterialApp(
            theme: campusMobileLightTheme,
            darkTheme: campusMobileDarkTheme,
            themeMode: mode,
            onGenerateRoute: campus_router.Router.generateRoute,
            home: ValueListenableBuilder(
              valueListenable: homeRefresh,
              builder: (context, value, child) => ContainerView(
                child: Center(
                  child: TextButton(
                    onPressed: () => Navigator.pushNamed(context, RoutePaths.MANAGE_SHUTTLE_VIEW),
                    child: const Text('Open shuttle management'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final homeLogo = find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName == 'assets/images/UCSanDiegoLogo-nav.png',
      );
      expect(homeLogo, findsOneWidget);

      for (final visitAddStops in [false, true]) {
        await tester.tap(find.text('Open shuttle management'));
        await tester.pumpAndSettle();
        expect(find.text('MANAGE SHUTTLE STOPS'), findsOneWidget);
        expect(appBar.title, isNull, reason: 'Shuttle titles must not replace the shared Home header.');

        if (visitAddStops) {
          await tester.tap(find.text('ADD MORE STOPS'));
          await tester.pumpAndSettle();
          expect(find.text('ADD SHUTTLE STOPS'), findsOneWidget);
          expect(appBar.title, isNull);
          await tester.enterText(find.byType(TextField), 'muir');
          await tester.pumpAndSettle();
          expect(find.text('Muir West'), findsOneWidget);
          await tester.pageBack();
          await tester.pumpAndSettle();
          expect(find.text('MANAGE SHUTTLE STOPS'), findsOneWidget);
        }

        await tester.pageBack();
        await tester.pumpAndSettle();
        homeRefresh.value++;
        await tester.pumpAndSettle();
        expect(homeLogo, findsOneWidget);
        expect(find.text('MANAGE SHUTTLE STOPS'), findsNothing);
        expect(find.text('ADD SHUTTLE STOPS'), findsNothing);
        expect(tester.takeException(), isNull);
      }
    });
  }
}
