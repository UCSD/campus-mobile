import 'dart:async';

import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/models/parking.dart';
import 'package:campus_mobile_experimental/core/models/spot_types.dart';
import 'package:campus_mobile_experimental/core/providers/bottom_nav.dart';
import 'package:campus_mobile_experimental/core/providers/cards.dart';
import 'package:campus_mobile_experimental/core/providers/parking.dart';
import 'package:campus_mobile_experimental/ui/common/card_container.dart';
import 'package:campus_mobile_experimental/ui/common/last_updated_widget.dart';
import 'package:campus_mobile_experimental/ui/parking/parking_card.dart';
import 'package:dots_indicator/dots_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:visibility_detector/visibility_detector.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final visibilityUpdateInterval = VisibilityDetectorController.instance.updateInterval;
  tearDownAll(() => VisibilityDetectorController.instance.updateInterval = visibilityUpdateInterval);

  setUp(() => TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.resumed));

  setUpAll(() async {
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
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

  testWidgets('does not show a timestamp before the first successful update', (tester) async {
    await _showCard(tester, provider: _ParkingProvider(null));

    expect(find.byType(LastUpdatedWidget), findsNothing);
    expect(find.textContaining('Last Updated'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('footer shows the timestamp and a failure note until recovery', (tester) async {
    final lastUpdated = DateTime.now().subtract(const Duration(minutes: 5));
    final parking = _ParkingProvider(lastUpdated);
    await _showCard(tester, provider: parking);
    const failureNote = 'Unable to refresh. Showing last available data.';

    expect(find.text('Last Updated: ${LastUpdatedWidget.determineText(lastUpdated)}'), findsOneWidget);
    expect(find.text(failureNote), findsNothing);

    parking.failed = true;
    parking.notifyListeners();
    await tester.pump();
    expect(find.text(failureNote), findsOneWidget);

    parking.failed = false;
    parking.notifyListeners();
    await tester.pump();
    expect(find.text(failureNote), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('timestamp and failure note fit a narrow phone screen', (tester) async {
    final parking = _ParkingProvider(DateTime.now().subtract(const Duration(minutes: 5)))..failed = true;
    await _showCard(tester, provider: parking, size: const Size(360, 640));

    expect(find.text('Last Updated: ${LastUpdatedWidget.determineText(parking.updatedAt!)}'), findsOneWidget);
    expect(find.text('Unable to refresh. Showing last available data.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('enabled card refreshes silently every minute', (tester) async {
    final parking = _ParkingProvider(DateTime.now());
    await _showCard(tester, provider: parking);

    await tester.pump(const Duration(seconds: 59));
    expect(parking.refreshModes, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(parking.refreshModes, [true]);
    await tester.pump(const Duration(seconds: 60));
    expect(parking.refreshModes, [true, true]);
  });

  testWidgets('manual card reload bypasses the automatic refresh limit', (tester) async {
    final parking = _ParkingProvider(DateTime.now());
    await _showCard(tester, provider: parking);

    tester.widget<CardContainer>(find.byType(CardContainer)).reload();
    await tester.pump();
    expect(parking.fetchForces, [true]);
  });

  testWidgets('offscreen parking card does not poll or refresh stale data', (tester) async {
    final parking = _ParkingProvider(DateTime.now().subtract(const Duration(minutes: 5)));
    await _showCard(tester, provider: parking, offscreen: true);

    expect(find.byType(ParkingCard, skipOffstage: false), findsOneWidget);
    expect(find.text('PARKING').hitTestable(), findsNothing);
    await tester.pump(const Duration(minutes: 3));
    expect(parking.refreshModes, isEmpty);
  });

  testWidgets('scrolling the card out of view pauses polling and returning resumes it', (tester) async {
    final parking = _ParkingProvider(DateTime.now());
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await _showCard(tester, provider: parking, scrollController: scroll);
    await tester.pump(const Duration(seconds: 30));

    scroll.jumpTo(700);
    await tester.pump();
    expect(find.byType(ParkingCard, skipOffstage: false), findsOneWidget);
    expect(find.text('PARKING').hitTestable(), findsNothing);
    await tester.pump(const Duration(minutes: 3));
    expect(parking.refreshModes, isEmpty);

    parking.updatedAt = DateTime.now().subtract(const Duration(minutes: 5));
    scroll.jumpTo(0);
    await tester.pump();
    await tester.pump();
    expect(parking.refreshModes, [true]);
    await tester.pump(const Duration(seconds: 60));
    expect(parking.refreshModes, [true, true]);
  });

  testWidgets('a covering route pauses polling and popping it resumes polling', (tester) async {
    final parking = _ParkingProvider(DateTime.now());
    await _showCard(tester, provider: parking);
    await tester.pump(const Duration(seconds: 30));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Manage lots'))));
    // Cross the old timer deadline before rebuilding the covered Home route.
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(minutes: 3));
    expect(parking.refreshModes, isEmpty);

    parking.updatedAt = DateTime.now().subtract(const Duration(minutes: 5));
    navigator.pop();
    await tester.pumpAndSettle();
    expect(parking.refreshModes, [true]);
    await tester.pump(const Duration(seconds: 60));
    expect(parking.refreshModes, [true, true]);
  });

  testWidgets('hidden card does not start polling', (tester) async {
    final parking = _ParkingProvider(DateTime.now());
    final cards = CardsDataProvider()..cardStates['parking'] = false;
    await _showCard(tester, provider: parking, cardsProvider: cards);

    await tester.pump(const Duration(minutes: 3));
    expect(parking.refreshModes, isEmpty);
  });

  testWidgets('hiding a mounted card cancels polling', (tester) async {
    final parking = _ParkingProvider(DateTime.now());
    final cards = CardsDataProvider();
    await _showCard(tester, provider: parking, cardsProvider: cards);
    await tester.pump(const Duration(seconds: 60));
    expect(parking.refreshModes, [true]);

    cards.cardStates['parking'] = false;
    cards.notifyListeners();
    await tester.pump();
    await tester.pump(const Duration(minutes: 3));
    expect(parking.refreshModes, [true]);
  });

  for (final tab in [NavigatorConstants.MAP_TAB, NavigatorConstants.PROFILE_TAB]) {
    testWidgets('card does not poll when tab $tab is selected', (tester) async {
      final parking = _ParkingProvider(DateTime.now());
      final navigation = BottomNavigationBarProvider()..currentIndex = tab;
      await _showCard(tester, provider: parking, navigationProvider: navigation);

      await tester.pump(const Duration(minutes: 3));
      expect(parking.refreshModes, isEmpty);
    });
  }

  testWidgets('switching tabs pauses polling and returning to Home resumes it', (tester) async {
    final parking = _ParkingProvider(DateTime.now());
    final navigation = BottomNavigationBarProvider();
    await _showCard(tester, provider: parking, navigationProvider: navigation);
    await tester.pump(const Duration(seconds: 30));

    navigation.currentIndex = NavigatorConstants.MAP_TAB;
    // Advance through the old deadline before rebuilding to check live tab state.
    await tester.pump(const Duration(seconds: 30));
    expect(parking.refreshModes, isEmpty);
    await tester.pump(const Duration(minutes: 3));
    expect(parking.refreshModes, isEmpty);

    navigation.currentIndex = NavigatorConstants.HOME_TAB;
    await tester.pump();
    await tester.pump(const Duration(seconds: 59));
    expect(parking.refreshModes, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(parking.refreshModes, [true]);
  });

  for (final state in AppLifecycleState.values.where((state) => state != AppLifecycleState.resumed)) {
    testWidgets('card does not start polling in ${state.name} lifecycle state', (tester) async {
      tester.binding.handleAppLifecycleStateChanged(state);
      final parking = _ParkingProvider(DateTime.now());
      await _showCard(tester, provider: parking);

      await tester.pump(const Duration(minutes: 3));
      expect(parking.refreshModes, isEmpty);
    });

    testWidgets('${state.name} pauses polling and resuming restarts it', (tester) async {
      final parking = _ParkingProvider(DateTime.now());
      await _showCard(tester, provider: parking);
      await tester.pump(const Duration(seconds: 30));

      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pump(const Duration(minutes: 3));
      expect(parking.refreshModes, isEmpty);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 59));
      expect(parking.refreshModes, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      expect(parking.refreshModes, [true]);
    });
  }

  for (final age in <Duration?>[null, const Duration(seconds: 60), const Duration(minutes: 5)]) {
    testWidgets('activation promptly refreshes ${age == null ? 'missing' : '$age old'} data', (tester) async {
      final parking = _ParkingProvider(age == null ? null : DateTime.now().subtract(age));
      await _showCard(tester, provider: parking);

      expect(parking.refreshModes, [true]);
      parking.notifyListeners();
      await tester.pump();
      expect(parking.refreshModes, [true]);
    });
  }

  testWidgets('returning after the card was hidden refreshes stale data promptly', (tester) async {
    final parking = _ParkingProvider(DateTime.now());
    final cards = CardsDataProvider();
    await _showCard(tester, provider: parking, cardsProvider: cards);

    cards.cardStates['parking'] = false;
    cards.notifyListeners();
    await tester.pump();
    parking.updatedAt = DateTime.now().subtract(const Duration(minutes: 5));
    await tester.pump(const Duration(minutes: 3));
    expect(parking.refreshModes, isEmpty);

    cards.cardStates['parking'] = true;
    cards.notifyListeners();
    await tester.pump();
    await tester.pump();
    expect(parking.refreshModes, [true]);
    await tester.pump(const Duration(seconds: 60));
    expect(parking.refreshModes, [true, true]);
  });

  testWidgets('enabled structures follow Manage Lots neighborhood and name order', (tester) async {
    final parking = _ParkingProvider(
      DateTime.now(),
      lots: ['Gilman', 'Athena', 'First Ave', 'Theatre District', 'Zebra', 'Hopkins', 'Scholars', 'South'],
      neighborhoods: {
        'Theatre District': 'Eighth College',
        'South': 'Health Sciences',
        'Athena': 'Health Sciences East',
        'First Ave': 'Hillcrest Medical',
        'Hopkins': 'North Campus',
        'Zebra': 'North Campus',
        'Scholars': 'North Torrey Pines',
        'Gilman': 'University Center',
      },
      disabledLots: {'Athena'},
    );
    await _showCard(tester, provider: parking);
    const expected = ['Theatre District', 'South', 'First Ave', 'Hopkins', 'Zebra', 'Scholars', 'Gilman'];
    for (var page = 0; page < expected.length; page++) {
      expect(find.text(expected[page].toUpperCase()).hitTestable(), findsOneWidget);
      final dots = tester.widget<DotsIndicator>(find.byType(DotsIndicator));
      expect(dots.position, page.toDouble());
      expect(dots.dotsCount, expected.length);
      if (page < expected.length - 1) {
        await tester.drag(find.byType(PageView), const Offset(-400, 0));
        await tester.pumpAndSettle();
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('enabling an earlier structure inserts it first while preserving the viewed lot', (tester) async {
    final parking = _ParkingProvider(
      DateTime.now(),
      lots: ['Gilman', 'South', 'Theatre District'],
      neighborhoods: {'Theatre District': 'Eighth College', 'South': 'Health Sciences', 'Gilman': 'University Center'},
      disabledLots: {'Theatre District'},
    );
    await _showCard(tester, provider: parking);
    expect(find.text('SOUTH').hitTestable(), findsOneWidget);
    expect(tester.widget<DotsIndicator>(find.byType(DotsIndicator)).position, 0);
    parking.disabledLots.clear();
    parking.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('SOUTH').hitTestable(), findsOneWidget);
    expect(tester.widget<DotsIndicator>(find.byType(DotsIndicator)).position, 1);
    await tester.drag(find.byType(PageView), const Offset(400, 0));
    await tester.pumpAndSettle();
    expect(find.text('THEATRE DISTRICT').hitTestable(), findsOneWidget);
    expect(tester.widget<DotsIndicator>(find.byType(DotsIndicator)).position, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('page position survives losing a selected lot', (tester) async {
    final parking = _ParkingProvider(DateTime.now(), lots: ['Athena', 'Scholars']);
    await _showCard(tester, provider: parking);

    await tester.drag(find.byType(PageView), const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(tester.widget<PageView>(find.byType(PageView)).controller!.page!.round(), 1);

    parking.lots.remove('Scholars');
    parking.notifyListeners();
    await tester.pump();

    expect(tester.widget<PageView>(find.byType(PageView)).controller!.page!.round(), 0);
    expect(tester.takeException(), isNull);
  });

  for (final reorder in [false, true]) {
    testWidgets('manual reload preserves the viewed lot and dots${reorder ? ' after reordering' : ''}', (tester) async {
      final parking = _ParkingProvider(DateTime.now(), lots: ['Athena', 'First Ave', 'Scholars', 'Gilman', 'South']);
      await _showCard(tester, provider: parking);
      for (var page = 0; page < 4; page++) {
        await tester.drag(find.byType(PageView), const Offset(-400, 0));
        await tester.pumpAndSettle();
      }
      expect(find.text('SOUTH').hitTestable(), findsOneWidget);
      expect(tester.widget<DotsIndicator>(find.byType(DotsIndicator)).position, 4);

      parking.reloadGate = Completer<void>();
      final reload = parking.fetchParkingData();
      await tester.pump();
      expect(find.byType(PageView), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      if (reorder) parking.lots.insert(0, parking.lots.removeLast());
      parking.reloadGate!.complete();
      await reload;
      await tester.pumpAndSettle();

      const expectedPage = 4;
      expect(tester.widget<PageView>(find.byType(PageView)).controller!.page!.round(), expectedPage);
      expect(tester.widget<DotsIndicator>(find.byType(DotsIndicator)).position, expectedPage.toDouble());
      expect(find.text('SOUTH').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final refreshedLots in [
    ['Scholars', 'Gilman'],
    ['Gilman', 'Athena', 'Scholars'],
  ]) {
    testWidgets('viewed lot survives a refresh to ${refreshedLots.join(', ')}', (tester) async {
      final parking = _ParkingProvider(DateTime.now(), lots: ['Athena', 'Scholars', 'Gilman']);
      await _showCard(tester, provider: parking);
      for (var page = 0; page < 2; page++) {
        await tester.drag(find.byType(PageView), const Offset(-400, 0));
        await tester.pumpAndSettle();
      }
      expect(find.text('SCHOLARS').hitTestable(), findsOneWidget);

      parking.lots.replaceRange(0, parking.lots.length, refreshedLots);
      parking.notifyListeners();
      await tester.pumpAndSettle();
      expect(tester.widget<PageView>(find.byType(PageView)).controller!.page!.round(), refreshedLots.length - 1);
      expect(find.text('SCHOLARS').hitTestable(), findsOneWidget);

      // A subsequent refresh must keep the same identity after the page moved.
      parking.lots.insert(0, parking.lots.removeLast());
      parking.notifyListeners();
      await tester.pumpAndSettle();
      expect(tester.widget<PageView>(find.byType(PageView)).controller!.page!.round(), refreshedLots.length - 1);
      expect(find.text('SCHOLARS').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('disposal cancels polling and lifecycle observation', (tester) async {
    final parking = _ParkingProvider(DateTime.now());
    await _showCard(tester, provider: parking);
    parking.updatedAt = DateTime.now().subtract(const Duration(minutes: 5));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 3));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(minutes: 3));
    expect(parking.refreshModes, isEmpty);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _showCard(
  WidgetTester tester, {
  Size size = const Size(400, 900),
  _ParkingProvider? provider,
  CardsDataProvider? cardsProvider,
  BottomNavigationBarProvider? navigationProvider,
  bool offscreen = false,
  ScrollController? scrollController,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final parking = provider ?? _ParkingProvider(DateTime.now());
  final cards = cardsProvider ?? CardsDataProvider();
  final navigation = navigationProvider ?? BottomNavigationBarProvider();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    parking.dispose();
    cards.dispose();
    navigation.dispose();
  });
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ParkingDataProvider>.value(value: parking),
        ChangeNotifierProvider<CardsDataProvider>.value(value: cards),
        ChangeNotifierProvider<BottomNavigationBarProvider>.value(value: navigation),
      ],
      child: MaterialApp(
        theme: ThemeData(
          useMaterial3: false,
          fontFamily: 'Brix Sans',
          textTheme: TextTheme(
            titleLarge: cardTitleStyleLight,
            titleMedium: titleMediumLight,
            titleSmall: titleSmallLight,
            bodyMedium: bodyMediumLight,
            labelLarge: labelLargeStyleLight,
          ),
        ),
        home: Scaffold(
          body: offscreen
              ? CustomScrollView(
                  slivers: [
                    SliverList(
                      delegate: SliverChildListDelegate([
                        const SizedBox(height: 1000),
                        Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: ParkingCard()),
                      ]),
                    ),
                  ],
                )
              : SingleChildScrollView(
                  controller: scrollController,
                  child: Column(
                    children: [
                      Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: ParkingCard()),
                      if (scrollController != null) const SizedBox(height: 2000),
                    ],
                  ),
                ),
        ),
      ),
    ),
  );
  await tester.pump();
}

class _ParkingProvider extends ParkingDataProvider {
  _ParkingProvider(this.updatedAt, {List<String>? lots, Map<String, String>? neighborhoods, Set<String>? disabledLots})
    : lots = lots ?? ['Athena', 'Scholars'],
      neighborhoods = neighborhoods ?? {},
      disabledLots = disabledLots ?? {};

  DateTime? updatedAt;
  bool failed = false;
  bool loading = false;
  Completer<void>? reloadGate;
  final List<String> lots;
  final Map<String, String> neighborhoods;
  final Set<String> disabledLots;
  final refreshModes = <bool>[];
  final fetchForces = <bool>[];

  @override
  Future<void> refreshParkingLots({bool silent = false, bool force = false}) async {
    refreshModes.add(silent);
  }

  @override
  Future<void> fetchParkingData({bool force = false}) async {
    fetchForces.add(force);
    loading = true;
    notifyListeners();
    await reloadGate?.future;
    loading = false;
    notifyListeners();
  }

  @override
  bool get refreshFailed => failed;

  @override
  DateTime? get lastUpdated => updatedAt;

  @override
  bool get isLoading => loading;

  @override
  String? get error => null;

  @override
  List<ParkingModel> get parkingModels => [
    for (final lot in lots) _modelFor(lot)..neighborhood = neighborhoods[lot] ?? 'Health Sciences',
  ];

  @override
  Map<String, bool> get parkingViewState => {for (final lot in lots) lot: !disabledLots.contains(lot)};

  @override
  Map<String, bool> get spotTypesState => {'A': true, 'B': true, 'S': true};

  @override
  Map<String, Spot> get spotTypeMap => {
    for (final key in ['A', 'B', 'S'])
      key: Spot(
        spotKey: key,
        name: 'Spot $key',
        logoBackgroundColor: '#000000',
        logoText: key,
        logoTextColor: '#FFFFFF',
      ),
  };

  @override
  Map<String, num> getApproxNumOfOpenSpots(String locationId) => {'Open': 75, 'Total': 300};
}

ParkingModel _modelFor(String lot) => ParkingModel(
  neighborhood: 'Health Sciences',
  isStructure: true,
  locationId: lot,
  locationName: lot,
  locationContext: 'Health Sciences East',
  locationProvider: 'Indect',
  availability: {
    for (final key in ['A', 'B', 'S']) key: {'Open': 25, 'Total': 100},
  },
);
