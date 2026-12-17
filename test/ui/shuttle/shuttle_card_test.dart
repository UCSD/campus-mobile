import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/models/shuttle_arrival.dart';
import 'package:campus_mobile_experimental/core/models/shuttle_stop.dart';
import 'package:campus_mobile_experimental/core/providers/cards.dart';
import 'package:campus_mobile_experimental/core/providers/shuttle.dart';
import 'package:campus_mobile_experimental/ui/common/card_container.dart';
import 'package:campus_mobile_experimental/ui/shuttle/shuttle_card.dart';
import 'package:campus_mobile_experimental/ui/shuttle/shuttle_display.dart';
import 'package:dots_indicator/dots_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // Use the app's actual fonts so narrow-screen measurements are realistic.
    final bodyFonts = FontLoader('Brix Sans')
      ..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansMedium.otf'))
      ..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansMedium-Italic.otf'))
      ..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansBold.otf'));
    final headingFonts = FontLoader('Refrigerator Deluxe')
      ..addFont(rootBundle.load('assets/fonts/Refrigerator Deluxe Bold.otf'));
    await bodyFonts.load();
    await headingFonts.load();
  });

  testWidgets('empty shuttle card is compact and has no dots', (tester) async {
    await _showCard(tester, stops: const []);

    expect(find.text('Add a stop to view real-time bus arrivals.'), findsOneWidget);
    expect(find.byType(DotsIndicator), findsNothing);
    expect(find.byType(ShuttleDisplay), findsNothing);
    expect(tester.getSize(find.byType(ShuttleCard)).height, lessThan(300));
    expect(tester.takeException(), isNull);
  });

  testWidgets('arrivals loading placeholder is content-sized', (tester) async {
    final provider = await _showCard(tester, stops: [_stop(1, 'Central Campus')]);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.getSize(find.byType(ShuttleDisplay)).height, closeTo(cardContentMinHeight, 0.1));
    expect(provider.arrivalsToRender, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('one stop with several arrivals fits its content without dots', (tester) async {
    await _showCard(tester, stops: [_stop(1, 'Central Campus')], arrivals: {1: _arrivals(3)});

    expect(find.text('Central Campus'), findsOneWidget);
    expect(find.text('Next Arrivals'), findsOneWidget);
    expect(find.byType(DotsIndicator), findsNothing);
    expect(find.byType(PageView), findsOneWidget);
    expect(tester.getSize(find.byType(ShuttleDisplay)).height, greaterThan(250));
    expect(tester.takeException(), isNull);
  });

  testWidgets('card height grows with arrival content', (tester) async {
    await _showCard(tester, stops: [_stop(1, 'Central Campus')], arrivals: {1: _arrivals(1)});
    final oneArrivalHeight = tester.getSize(find.byType(ShuttleCard)).height;

    await _showCard(tester, stops: [_stop(1, 'Central Campus')], arrivals: {1: _arrivals(3)});
    final threeArrivalHeight = tester.getSize(find.byType(ShuttleCard)).height;

    expect(threeArrivalHeight, greaterThan(oneArrivalHeight + 50));
    expect(tester.takeException(), isNull);
  });

  testWidgets('three stops fit a narrow screen, swipe between pages, and reload resets to the first', (tester) async {
    final stops = [_stop(1, 'Central Campus'), _stop(2, 'Muir'), _stop(3, 'Warren')];
    final provider = await _showCard(
      tester,
      stops: stops,
      arrivals: {for (final stop in stops) stop.id: _arrivals(3)},
      size: const Size(320, 900),
    );

    expect(find.byType(PageView), findsOneWidget);
    expect(find.text('Central Campus'), findsOneWidget);
    expect(find.byType(DotsIndicator), findsOneWidget);
    var dots = tester.widget<DotsIndicator>(find.byType(DotsIndicator));
    expect(dots.dotsCount, 3);
    expect(dots.position, 0);
    expect(tester.takeException(), isNull);

    await tester.drag(_swipeArea(), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Muir'), findsOneWidget);
    expect(find.text('Central Campus'), findsNothing);
    dots = tester.widget<DotsIndicator>(find.byType(DotsIndicator));
    expect(dots.position, 1);

    await tester.drag(_swipeArea(), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Warren'), findsOneWidget);
    expect(tester.widget<DotsIndicator>(find.byType(DotsIndicator)).position, 2);

    // Swiping past the final stop stays on the final stop.
    await tester.drag(_swipeArea(), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(tester.widget<DotsIndicator>(find.byType(DotsIndicator)).position, 2);

    await tester.drag(_swipeArea(), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Muir'), findsOneWidget);
    expect(tester.widget<DotsIndicator>(find.byType(DotsIndicator)).position, 1);

    final cardContainer = tester.widget<CardContainer>(find.byType(CardContainer));
    cardContainer.reload();
    await tester.pumpAndSettle();
    expect(provider.fetchCalls, [true]);
    expect(find.text('Central Campus'), findsOneWidget);
    expect(tester.widget<DotsIndicator>(find.byType(DotsIndicator)).position, 0);
    expect(tester.takeException(), isNull);
  });

  for (final releaseDirection in [-1.0, 1.0]) {
    final releaseName = releaseDirection > 0 ? 'rightward' : 'leftward';
    testWidgets('reversing a $releaseName swipe returns to the current stop', (tester) async {
      final stops = [_stop(1, 'Central Campus'), _stop(2, 'Muir'), _stop(3, 'Warren')];
      await _showCard(tester, stops: stops, arrivals: {for (final stop in stops) stop.id: _arrivals(1)});

      await tester.drag(_swipeArea(), const Offset(-250, 0));
      await tester.pumpAndSettle();
      expect(tester.widget<DotsIndicator>(find.byType(DotsIndicator)).position, 1);

      final gesture = await tester.startGesture(tester.getCenter(_swipeArea()));
      await gesture.moveBy(Offset(-30 * releaseDirection, 0), timeStamp: const Duration(milliseconds: 50));
      await gesture.moveBy(Offset(-140 * releaseDirection, 0), timeStamp: const Duration(milliseconds: 100));
      // Keep the net displacement opposite to the fast release direction.
      await gesture.moveBy(Offset(20 * releaseDirection, 0), timeStamp: const Duration(milliseconds: 400));
      await gesture.moveBy(Offset(20 * releaseDirection, 0), timeStamp: const Duration(milliseconds: 410));
      await gesture.moveBy(Offset(20 * releaseDirection, 0), timeStamp: const Duration(milliseconds: 420));
      await gesture.up(timeStamp: const Duration(milliseconds: 430));
      await tester.pumpAndSettle();

      expect(find.text('Muir'), findsOneWidget);
      expect(tester.widget<DotsIndicator>(find.byType(DotsIndicator)).position, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('vertical drags do not change the shuttle stop', (tester) async {
    final stops = [_stop(1, 'Central Campus'), _stop(2, 'Muir'), _stop(3, 'Warren')];
    await _showCard(tester, stops: stops, arrivals: {for (final stop in stops) stop.id: _arrivals(3)});

    await tester.drag(_swipeArea(), const Offset(0, -200));
    await tester.pumpAndSettle();

    expect(find.text('Central Campus'), findsOneWidget);
    expect(tester.widget<DotsIndicator>(find.byType(DotsIndicator)).position, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pages follow the finger and both visible stops fit during a swipe', (tester) async {
    final stops = [
      _stop(1, 'Muir'),
      _stop(2, 'Central Campus Trolley Station with a very long stop name that wraps across several lines'),
    ];
    await _showCard(
      tester,
      stops: stops,
      arrivals: {1: <ArrivingShuttle>[], 2: _arrivals(3)},
      size: const Size(320, 900),
    );
    final shortHeight = tester.getSize(_swipeArea()).height;
    final initialLeft = tester.getTopLeft(_display(1)).dx;
    final gesture = await tester.startGesture(tester.getCenter(_swipeArea()));
    await gesture.moveBy(const Offset(-30, 0), timeStamp: const Duration(milliseconds: 50));
    await gesture.moveBy(const Offset(-100, 0), timeStamp: const Duration(milliseconds: 100));
    await tester.pump();
    await tester.pump();

    final controller = tester.widget<PageView>(_swipeArea()).controller!;
    expect(controller.page, inExclusiveRange(0, 1));
    expect(tester.getTopLeft(_display(1)).dx, lessThan(initialLeft));
    final tallHeight = tester.getSize(_display(2)).height;
    expect(tallHeight, greaterThan(375));
    expect(tester.getSize(_swipeArea()).height, greaterThanOrEqualTo(tallHeight));

    await gesture.moveBy(const Offset(-250, 0), timeStamp: const Duration(milliseconds: 400));
    await gesture.up(timeStamp: const Duration(milliseconds: 410));
    await tester.pumpAndSettle();
    expect(controller.page, closeTo(1, 0.001));
    expect(tester.getSize(_swipeArea()).height, closeTo(tallHeight, 0.1));

    await tester.drag(_swipeArea(), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(controller.page, closeTo(0, 0.001));
    expect(tester.getSize(_swipeArea()).height, closeTo(shortHeight, 0.1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('live arrival changes resize the viewed page', (tester) async {
    final provider = await _showCard(tester, stops: [_stop(1, 'Central Campus')], arrivals: {1: <ArrivingShuttle>[]});
    final emptyHeight = tester.getSize(_swipeArea()).height;
    provider.arrivalsToRender[1] = _arrivals(3);
    provider.notifyListeners();
    await tester.pumpAndSettle();

    expect(tester.getSize(_swipeArea()).height, greaterThan(emptyHeight + 100));
    expect(tester.getSize(_swipeArea()).height, closeTo(tester.getSize(_display(1)).height, 0.1));
    expect(find.text('9 min'), findsOneWidget);

    provider.arrivalsToRender[1] = <ArrivingShuttle>[];
    provider.notifyListeners();
    await tester.pumpAndSettle();
    expect(tester.getSize(_swipeArea()).height, closeTo(emptyHeight, 0.1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('page height is measured again after width and text size change', (tester) async {
    await _showCard(
      tester,
      stops: [_stop(1, 'Central Campus Trolley Station with a very long stop name that wraps across several lines')],
      arrivals: {1: _arrivals(3)},
      size: const Size(600, 900),
    );
    final wideHeight = tester.getSize(_swipeArea()).height;
    tester.view.physicalSize = const Size(400, 900);
    await tester.pumpAndSettle();
    final narrowHeight = tester.getSize(_swipeArea()).height;
    expect(narrowHeight, greaterThan(wideHeight));
    expect(narrowHeight, closeTo(tester.getSize(_display(1)).height, 0.1));

    tester.platformDispatcher.textScaleFactorTestValue = 1.2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(tester.getSize(_swipeArea()).height, greaterThan(narrowHeight));
    expect(tester.getSize(_swipeArea()).height, closeTo(tester.getSize(_display(1)).height, 0.1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('removing all stops resets the pager when stops are added back', (tester) async {
    final stops = [_stop(1, 'Central Campus'), _stop(2, 'Muir'), _stop(3, 'Warren')];
    final provider = await _showCard(tester, stops: stops, arrivals: {for (final stop in stops) stop.id: _arrivals(1)});
    await tester.drag(_swipeArea(), const Offset(-300, 0));
    await tester.pumpAndSettle();
    await tester.drag(_swipeArea(), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(tester.widget<PageView>(_swipeArea()).controller!.page, closeTo(2, 0.001));

    final removed = List<ShuttleStopModel>.of(provider.stops);
    provider.stops.clear();
    provider.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.byType(PageView), findsNothing);
    provider.stops.addAll(removed);
    provider.notifyListeners();
    await tester.pumpAndSettle();

    expect(tester.widget<PageView>(_swipeArea()).controller!.page, closeTo(0, 0.001));
    expect(find.text('Central Campus'), findsOneWidget);
    expect(tester.widget<DotsIndicator>(find.byType(DotsIndicator)).position, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('refresh reattaches at the viewed page and reload reattaches at the first', (tester) async {
    final stops = [_stop(1, 'Central Campus'), _stop(2, 'Muir')];
    final provider = await _showCard(tester, stops: stops, arrivals: {for (final stop in stops) stop.id: _arrivals(1)});
    await tester.drag(_swipeArea(), const Offset(-300, 0));
    await tester.pumpAndSettle();

    provider.loading = true;
    provider.notifyListeners();
    await tester.pump();
    expect(find.byType(PageView), findsNothing);
    provider.loading = false;
    provider.notifyListeners();
    await tester.pumpAndSettle();
    expect(tester.widget<PageView>(_swipeArea()).controller!.page, closeTo(1, 0.001));

    tester.widget<CardContainer>(find.byType(CardContainer)).reload();
    provider.loading = true;
    provider.notifyListeners();
    await tester.pump();
    provider.loading = false;
    provider.notifyListeners();
    await tester.pumpAndSettle();
    expect(tester.widget<PageView>(_swipeArea()).controller!.page, closeTo(0, 0.001));
    expect(tester.widget<DotsIndicator>(find.byType(DotsIndicator)).position, 0);
    expect(provider.fetchCalls, [true]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('one stop with no arrivals shows the empty-arrivals message', (tester) async {
    await _showCard(tester, stops: [_stop(1, 'Central Campus')], arrivals: {1: <ArrivingShuttle>[]});

    expect(find.text('No arrivals found.'), findsOneWidget);
    expect(find.text('Next Arrivals'), findsNothing);
    expect(find.byType(DotsIndicator), findsNothing);
    expect(tester.getSize(find.byType(ShuttleDisplay)).height, lessThan(250));
    expect(tester.takeException(), isNull);
  });

  testWidgets('removing the viewed stop falls back to an existing page', (tester) async {
    final stops = [_stop(1, 'Central Campus'), _stop(2, 'Muir'), _stop(3, 'Warren')];
    final provider = await _showCard(tester, stops: stops, arrivals: {for (final stop in stops) stop.id: _arrivals(2)});

    await tester.drag(_swipeArea(), const Offset(-300, 0));
    await tester.pumpAndSettle();
    await tester.drag(_swipeArea(), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Warren'), findsOneWidget);

    provider.stops.removeRange(1, provider.stops.length);
    provider.notifyListeners();
    await tester.pumpAndSettle();

    expect(find.text('Central Campus'), findsOneWidget);
    expect(find.text('Warren'), findsNothing);
    expect(find.byType(DotsIndicator), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('removing the viewed stop resets the page for when stops are added back', (tester) async {
    final stops = [_stop(1, 'Central Campus'), _stop(2, 'Muir'), _stop(3, 'Warren')];
    final provider = await _showCard(tester, stops: stops, arrivals: {for (final stop in stops) stop.id: _arrivals(2)});

    await tester.drag(_swipeArea(), const Offset(-300, 0));
    await tester.pumpAndSettle();
    await tester.drag(_swipeArea(), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Warren'), findsOneWidget);

    final removed = provider.stops.sublist(1);
    provider.stops.removeRange(1, provider.stops.length);
    provider.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('Central Campus'), findsOneWidget);

    // Adding stops back must not jump to the stale third page.
    provider.stops.addAll(removed);
    provider.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('Central Campus'), findsOneWidget);
    expect(find.text('Warren'), findsNothing);
    expect(tester.widget<DotsIndicator>(find.byType(DotsIndicator)).position, 0);
    expect(tester.takeException(), isNull);
  });
  testWidgets('dark mode renders the shuttle card with the dark active dot color', (tester) async {
    final stops = [_stop(1, 'Central Campus'), _stop(2, 'Muir')];
    await _showCard(
      tester,
      stops: stops,
      arrivals: {for (final stop in stops) stop.id: _arrivals(2)},
      brightness: Brightness.dark,
    );

    final context = tester.element(find.byType(ShuttleCard));
    expect(Theme.of(context).brightness, Brightness.dark);
    final dots = tester.widget<DotsIndicator>(find.byType(DotsIndicator));
    expect(dots.decorator.activeColor, dotsSelectedColorDark);
    expect(find.text('SHUTTLE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Finder _swipeArea() => find.byType(PageView);

Finder _display(int stopId) => find.byWidgetPredicate((widget) => widget is ShuttleDisplay && widget.stop.id == stopId);

Future<_ShuttleProvider> _showCard(
  WidgetTester tester, {
  required List<ShuttleStopModel> stops,
  Map<int, List<ArrivingShuttle>> arrivals = const {},
  Size size = const Size(400, 900),
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final provider = _ShuttleProvider(stops: stops, arrivals: arrivals);
  final cards = CardsDataProvider();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    provider.dispose();
    cards.dispose();
  });

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ShuttleDataProvider>.value(value: provider),
        ChangeNotifierProvider<CardsDataProvider>.value(value: cards),
      ],
      child: MaterialApp(
        theme: _theme(brightness),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: ShuttleCard()),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
  return provider;
}

ThemeData _theme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  return ThemeData(
    useMaterial3: false,
    brightness: brightness,
    fontFamily: 'Brix Sans',
    textTheme: TextTheme(
      titleLarge: isDark ? cardTitleStyleDark : cardTitleStyleLight,
      titleMedium: isDark ? titleMediumDark : titleMediumLight,
      titleSmall: isDark ? titleSmallDark : titleSmallLight,
      bodyMedium: isDark ? bodyMediumDark : bodyMediumLight,
      labelLarge: isDark ? labelLargeStyleDark : labelLargeStyleLight,
    ),
    colorScheme: ColorScheme.fromSwatch(primarySwatch: ColorPrimary).copyWith(
      brightness: brightness,
      surface: isDark ? darkButtonColor : lightButtonColor,
      secondary: isDark ? lightAccentColor : darkAccentColor,
    ),
  );
}

ShuttleStopModel _stop(int id, String name) => ShuttleStopModel(lat: 32.88, lon: -117.24, id: id, name: name);

List<ArrivingShuttle> _arrivals(int count) {
  const routeNames = ['Campus Loop', 'Mesa Shuttle', 'North Route'];
  const routeColors = ['#00629B', '#C69214', '#182B49'];
  return List.generate(
    count,
    (index) => ArrivingShuttle(
      routeId: index + 1,
      routeName: routeNames[index % routeNames.length],
      routeColor: routeColors[index % routeColors.length],
      secondsToArrival: (index + 1) * 180,
    ),
  );
}

class _ShuttleProvider extends ShuttleDataProvider {
  _ShuttleProvider({required this.stops, Map<int, List<ArrivingShuttle>> arrivals = const {}}) {
    arrivalsToRender = Map<int, List<ArrivingShuttle>>.of(arrivals);
  }

  final List<ShuttleStopModel> stops;
  final List<bool> fetchCalls = [];
  bool loading = false;

  @override
  List<ShuttleStopModel> get stopsToRender => stops;

  @override
  bool get isLoading => loading;

  @override
  String? get error => null;

  @override
  Future<void> fetchStops(bool reloading, {bool force = false}) async {
    fetchCalls.add(reloading);
  }
}
