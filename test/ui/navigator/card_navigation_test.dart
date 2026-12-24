import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_router.dart' as campus_router;
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/models/availability.dart';
import 'package:campus_mobile_experimental/core/models/dining.dart' show DiningModel, RegularHours;
import 'package:campus_mobile_experimental/core/models/events.dart';
import 'package:campus_mobile_experimental/core/models/news.dart';
import 'package:campus_mobile_experimental/core/models/spot_types.dart';
import 'package:campus_mobile_experimental/core/providers/availability.dart';
import 'package:campus_mobile_experimental/core/providers/classes.dart';
import 'package:campus_mobile_experimental/core/providers/dining.dart';
import 'package:campus_mobile_experimental/core/providers/events.dart';
import 'package:campus_mobile_experimental/core/providers/news.dart';
import 'package:campus_mobile_experimental/core/providers/parking.dart';
import 'package:campus_mobile_experimental/ui/common/container_view.dart';
import 'package:campus_mobile_experimental/ui/navigator/top.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

typedef _Destination = (String, String, Object?);

void main() {
  testWidgets('a local title works without the shared app-bar provider', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ContainerView(title: 'LOCAL TITLE', child: SizedBox()),
      ),
    );
    expect(find.text('LOCAL TITLE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  final story = Item(
    date: DateTime(2026, 12, 23),
    title: 'Test story',
    description: 'Test description',
    image: '',
    link: '',
  );
  final newsList = (RoutePaths.NEWS_VIEW_ALL, 'NEWS', null);
  final newsDetail = (RoutePaths.NEWS_DETAIL_VIEW, 'NEWS', story);
  _testNavigation('News', [
    [newsList],
    [newsDetail],
    [newsList, newsDetail],
  ], () => [ChangeNotifierProvider<NewsDataProvider>(create: (_) => NewsDataProvider())]);

  final event = EventModel(
    title: 'Test event',
    startDate: DateTime(2026, 12, 23, 12),
    endDate: DateTime(2026, 12, 23, 13),
    imageHQ: '',
    imageThumb: '',
  );
  final eventsList = (RoutePaths.EVENTS_VIEW_ALL, 'EVENTS', null);
  final eventDetail = (RoutePaths.EVENT_DETAIL_VIEW, 'EVENTS', event);
  _testNavigation('Events', [
    [eventsList],
    [eventDetail],
    [eventsList, eventDetail],
  ], () => [ChangeNotifierProvider<EventsDataProvider>(create: (_) => EventsDataProvider())]);

  final dining = DiningModel(
    name: 'Test dining location',
    address: '',
    description: '',
    location: '',
    paymentFilterTypes: '',
    paymentOptions: [],
    regularHours: RegularHours(),
    tel: '',
  );
  final diningList = (RoutePaths.DINING_VIEW_ALL_DINING_OPTIONS, 'DINING', null);
  final diningDetail = (RoutePaths.DINING_OPTION_DETAIL_VIEW, 'DINING', dining);
  final diningFilters = (RoutePaths.DINING_PAYMENT_FILTER_VIEW, 'DINING', null);
  _testNavigation(
    'Dining',
    [
      [diningList],
      [diningDetail],
      [diningFilters],
      [diningList, diningDetail],
      [diningList, diningFilters],
    ],
    () => [
      ChangeNotifierProvider<DiningDataProvider>(create: (_) => DiningDataProvider()),
      ChangeNotifierProvider<AvailabilityDataProvider>(create: (_) => _EmptyAvailabilityProvider()),
    ],
  );
  _testNavigation('Class Schedule', [
    [(RoutePaths.CLASS_SCHEDULE_VIEW_ALL, 'CLASS SCHEDULE', null)],
  ], () => [ChangeNotifierProvider<ClassScheduleDataProvider>(create: (_) => ClassScheduleDataProvider())]);

  final location = SubLocations(id: 1, name: 'Test location', percentage: 0.25, isActive: true, floors: []);
  _testNavigation('Availability', [
    [(RoutePaths.MANAGE_AVAILABILITY_VIEW, 'MANAGE LOCATIONS', null)],
    [(RoutePaths.AVAILABILITY_DETAILED_VIEW, 'BUSYNESS', location)],
  ], () => [ChangeNotifierProvider<AvailabilityDataProvider>(create: (_) => _EmptyAvailabilityProvider())]);

  _testNavigation('Parking', [
    [(RoutePaths.MANAGE_PARKING_VIEW, 'MANAGE LOTS', null)],
    [(RoutePaths.SPOT_TYPES_VIEW, 'MANAGE SPOTS', null)],
  ], () => [ChangeNotifierProvider<ParkingDataProvider>(create: (_) => _EmptyParkingProvider())]);
}

void _testNavigation(String card, List<List<_Destination>> visits, List<SingleChildWidget> Function() providers) {
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('${mode.name}: $card titles stay local when returning Home', (tester) async {
      final appBar = CustomAppBar();
      final homeHeader = appBar.appBar;
      final refresh = ValueNotifier(0);
      var currentVisit = visits.first;
      addTearDown(appBar.dispose);
      addTearDown(refresh.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<CustomAppBar>.value(value: appBar),
            ...providers(),
          ],
          child: MaterialApp(
            theme: campusMobileLightTheme,
            darkTheme: campusMobileDarkTheme,
            themeMode: mode,
            onGenerateRoute: campus_router.Router.generateRoute,
            // Retain Home's shared header, as BottomTabBar does, and rebuild
            // it explicitly so a stale title cannot hide behind an old widget.
            home: ValueListenableBuilder<int>(
              valueListenable: refresh,
              builder: (context, value, child) => ContainerView(
                child: Center(
                  child: TextButton(
                    onPressed: () =>
                        Navigator.pushNamed(context, currentVisit.first.$1, arguments: currentVisit.first.$3),
                    child: const Text('Open card screen'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final logo = find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName == 'assets/images/UCSanDiegoLogo-nav.png',
      );
      expect(logo, findsOneWidget);

      for (final visit in visits) {
        currentVisit = visit;
        for (var index = 0; index < visit.length; index++) {
          final destination = visit[index];
          if (index == 0) {
            await tester.tap(find.text('Open card screen'));
          } else {
            tester.state<NavigatorState>(find.byType(Navigator)).pushNamed(destination.$1, arguments: destination.$3);
          }
          await tester.pumpAndSettle();
          expect(find.text(destination.$2), findsOneWidget);
          expect(appBar.title, isNull, reason: '${destination.$1} must not replace the shared Home title.');
          expect(appBar.appBar, same(homeHeader));
          // Rebuilding an underlying screen must not overwrite the active title.
          refresh.value++;
          await tester.pumpAndSettle();
          expect(find.text(destination.$2), findsOneWidget);
        }

        for (var index = visit.length - 1; index >= 0; index--) {
          await tester.pageBack();
          await tester.pumpAndSettle();
          if (index > 0) expect(find.text(visit[index - 1].$2), findsOneWidget);
        }
        expect(find.text('Open card screen'), findsOneWidget);
        expect(logo, findsOneWidget);
        refresh.value++;
        await tester.pumpAndSettle();
        expect(logo, findsOneWidget);
        expect(appBar.appBar, same(homeHeader));
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }
}

class _EmptyAvailabilityProvider extends AvailabilityDataProvider {
  @override
  List<AvailabilityModel?> get availabilityModels => [];
}

class _EmptyParkingProvider extends ParkingDataProvider {
  @override
  SpotTypeModel get spotTypeModel => SpotTypeModel(spots: []);
}
