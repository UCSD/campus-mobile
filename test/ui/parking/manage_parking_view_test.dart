import 'dart:io';
import 'dart:ui' as ui;

import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_router.dart' as app_router;
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/models/parking.dart';
import 'package:campus_mobile_experimental/core/providers/parking.dart';
import 'package:campus_mobile_experimental/core/providers/bottom_nav.dart';
import 'package:campus_mobile_experimental/core/providers/cards.dart';
import 'package:campus_mobile_experimental/ui/navigator/top.dart';
import 'package:campus_mobile_experimental/ui/parking/manage_parking_view.dart';
import 'package:campus_mobile_experimental/ui/parking/parking_card.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:visibility_detector/visibility_detector.dart';

void main() {
  setUpAll(() async {
    final fonts = FontLoader('Brix Sans')
      ..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansMedium.otf'))
      ..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansMedium-Italic.otf'))
      ..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansBold.otf'));
    await fonts.load();
    await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    await (FontLoader(
      'Refrigerator Deluxe',
    )..addFont(rootBundle.load('assets/fonts/Refrigerator Deluxe Bold.otf'))).load();
  });

  for (final brightness in Brightness.values) {
    testWidgets('narrow ${brightness.name} screen fits names and scrolls all sections together', (tester) async {
      final parking = _ParkingProvider([
        _model('Athena', 'Health Sciences East'),
        _model('First Ave', 'Hillcrest Medical'),
        _model('Gilman', 'University Center'),
        _model('Hopkins', 'North Campus'),
        _model('Scholars', 'North Torrey Pines'),
        _model('South', 'Health Sciences'),
        _model('Theatre District', 'Eighth College'),
      ])..states['Athena'] = true;
      await _showView(tester, parking, navigate: true, size: const Size(360, 640), brightness: brightness);
      await tester.tap(find.text('Open Manage Lots'));
      await tester.pumpAndSettle();
      expect(find.text('Eighth College').hitTestable(), findsOneWidget);
      expect(find.text('Done'), findsNothing);
      expect(_switchFinder('Hopkins').hitTestable(), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('Eighth College')).style,
        brightness == Brightness.dark ? titleMediumDark.copyWith(color: darkPrimaryColor2) : titleMediumLight,
      );
      final headingStyle = tester.widget<Text>(find.text('Eighth College')).style!;
      expect(headingStyle.fontSize, 22);
      expect(headingStyle.fontWeight, FontWeight.w700);
      expect(
        tester.widget<Text>(find.text('Theatre District')).style,
        brightness == Brightness.dark ? parkingStructureTextDark : parkingStructureTextLight,
      );
      expect(tester.widget<Text>(find.text('Theatre District')).style!.fontSize, 20);
      expect(_switch(tester, 'Theatre District').inactiveTrackColor, agnosticDisabled);
      expect(tester.getSize(find.byKey(const ValueKey('Theatre District'))).height, greaterThanOrEqualTo(48));
      expect(
        tester.getRect(find.text('Theatre District')).right,
        lessThanOrEqualTo(tester.getRect(_switchFinder('Theatre District')).left),
      );
      final divider = tester.widget<Divider>(find.byType(Divider).first);
      expect(divider.color, brightness == Brightness.dark ? listTileDividerColorDark : listTileDividerColorLight);
      final previewDirectory = Platform.environment['PARKING_PREVIEW_DIR'];
      if (previewDirectory != null) {
        await tester.runAsync(() async {
          final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('parking-preview')));
          final preview = await boundary.toImage(pixelRatio: 2);
          final bytes = await preview.toByteData(format: ui.ImageByteFormat.png);
          await Directory(previewDirectory).create(recursive: true);
          await File('$previewDirectory/${brightness.name}.png').writeAsBytes(bytes!.buffer.asUint8List());
          preview.dispose();
        });
      }
      // Extra structures exercise scrolling beyond the current seven locations.
      parking.models.addAll([for (var i = 0; i < 5; i++) _model('Extra $i', 'North Campus')]);
      parking.notifyListeners();
      await tester.pump();
      await tester.scrollUntilVisible(_switchFinder('Gilman'), 200);
      await tester.pumpAndSettle();
      await tester.ensureVisible(_switchFinder('Gilman'));
      await tester.pumpAndSettle();
      expect(find.text('University Center').hitTestable(), findsOneWidget);
      expect(find.text('Eighth College').hitTestable(), findsNothing);
      await tester.tap(_switchFinder('Gilman'));
      await tester.pumpAndSettle();
      expect(_switch(tester, 'Gilman').value, isTrue);
      expect(parking.states['Athena'], isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets('long names fit beside switches with enlarged text in ${brightness.name} theme', (tester) async {
      const name = 'Theatre District Parking Structure';
      await _showView(
        tester,
        _ParkingProvider([_model(name, 'A neighborhood with a longer name')]),
        size: const Size(360, 640),
        brightness: brightness,
        textScaler: TextScaler.linear(1.5),
      );
      expect(find.text(name).hitTestable(), findsOneWidget);
      expect(tester.getRect(find.text(name)).right, lessThanOrEqualTo(tester.getRect(_switchFinder(name)).left));
      expect(tester.getSize(find.byKey(const ValueKey(name))).height, greaterThanOrEqualTo(48));
      await tester.tap(_switchFinder(name));
      await tester.pumpAndSettle();
      expect(_switch(tester, name).value, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('displays expanded neighborhood sections with sorted structure switches', (tester) async {
    final parking = _ParkingProvider([
      _model('Zulu', 'North'),
      _model('Athena', 'Health Sciences'),
      _model('Alpha', 'North'),
      _model('Surface', 'Hidden', isStructure: false),
    ])..states['Athena'] = true;
    await _showView(tester, parking);

    expect(find.text('MANAGE LOTS'), findsOneWidget);
    expect(find.text('Neighborhoods'), findsNothing);
    expect(find.text('Parking Structures'), findsNothing);
    expect(find.text('Hidden'), findsNothing);
    expect(find.text('Surface'), findsNothing);
    expect(find.byType(ListView), findsOneWidget);
    expect(find.byType(CupertinoSwitch), findsNWidgets(3));
    expect(find.byType(Divider), findsOneWidget);
    expect(tester.getTopLeft(find.text('Health Sciences')).dy, lessThan(tester.getTopLeft(find.text('Athena')).dy));
    expect(tester.getTopLeft(find.text('North')).dy, lessThan(tester.getTopLeft(find.text('Alpha')).dy));
    expect(tester.getTopLeft(find.text('Alpha')).dy, lessThan(tester.getTopLeft(find.text('Zulu')).dy));
    expect(_switch(tester, 'Athena').value, isTrue);
    expect(_switch(tester, 'Alpha').value, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('switches update the provider without keeping separate selection state', (tester) async {
    final parking = _ParkingProvider([_model('Athena', 'Health Sciences')]);
    await _showView(tester, parking);
    await tester.tap(_switchFinder('Athena'));
    await tester.pumpAndSettle();
    expect(parking.toggleCalls, [('Athena', 0)]);
    expect(parking.states['Athena'], isTrue);
    expect(_switch(tester, 'Athena').value, isTrue);
    await tester.tap(_switchFinder('Athena'));
    await tester.pumpAndSettle();
    expect(parking.toggleCalls.last, ('Athena', 1));
    expect(_switch(tester, 'Athena').value, isFalse);
  });

  testWidgets('the global limit spans neighborhoods and allows deselection then replacement', (tester) async {
    final parking = _ParkingProvider([
      for (var i = 0; i < 11; i++) _model('Structure ${i.toString().padLeft(2, '0')}', i < 6 ? 'North' : 'South'),
    ]);
    for (var i = 0; i < 10; i++) {
      parking.states['Structure ${i.toString().padLeft(2, '0')}'] = true;
    }
    await _showView(tester, parking);
    await tester.scrollUntilVisible(_switchFinder('Structure 10'), 300);
    await tester.tap(_switchFinder('Structure 10'));
    await tester.pumpAndSettle();
    expect(find.text(ParkingConstants.LOT_MAX_TITLE), findsOneWidget);
    expect(find.text(ParkingConstants.LOT_MAX_DESC), findsOneWidget);
    expect(parking.toggleCalls, isEmpty);
    expect(parking.states['Structure 10'], isFalse);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    await tester.tap(_switchFinder('Structure 09'));
    await tester.pumpAndSettle();
    expect(parking.toggleCalls, [('Structure 09', 10)]);
    expect(parking.states.values.where((value) => value), hasLength(9));
    await tester.tap(_switchFinder('Structure 10'));
    await tester.pumpAndSettle();
    expect(parking.toggleCalls.last, ('Structure 10', 9));
    expect(parking.states.values.where((value) => value), hasLength(10));
    expect(_switch(tester, 'Structure 10').value, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the limit counts current selections outside the displayed sections', (tester) async {
    final parking = _ParkingProvider([_model('Athena', 'Health Sciences')]);
    await _showView(tester, parking);
    // Change live state without rebuilding to ensure callbacks do not use a captured count.
    parking.states.addAll({for (var i = 0; i < 10; i++) 'Hidden $i': true});
    await tester.tap(_switchFinder('Athena'));
    await tester.pumpAndSettle();
    expect(find.text(ParkingConstants.LOT_MAX_TITLE), findsOneWidget);
    expect(parking.toggleCalls, isEmpty);
    expect(parking.states['Athena'], isFalse);
  });

  testWidgets('Manage Lots opens the grouped route directly and Back pops it', (tester) async {
    final parking = _ParkingProvider([_model('Athena', 'Health Sciences')]);
    await _showView(tester, parking, navigate: true);
    await tester.tap(find.text('Open Manage Lots'));
    await tester.pumpAndSettle();
    expect(find.byType(ManageParkingView), findsOneWidget);
    expect(find.text('MANAGE LOTS'), findsOneWidget);
    expect(find.text('Done'), findsNothing);
    expect(find.text('Athena'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Previous screen'), findsOneWidget);
    expect(find.byType(ManageParkingView), findsNothing);
    expect(parking.fetchCalls, 0);
  });

  testWidgets('Back preserves selections and returns without changing tabs or saving again', (tester) async {
    final parking = _ParkingProvider([_model('Athena', 'Health Sciences')]);
    await _showView(tester, parking, navigate: true);
    await tester.tap(find.text('Open Manage Lots'));
    await tester.pumpAndSettle();
    await tester.tap(_switchFinder('Athena'));
    await tester.pumpAndSettle();
    expect(find.text('Done'), findsNothing);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Previous screen'), findsOneWidget);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    expect(navigator.canPop(), isFalse);
    final context = tester.element(find.text('Previous screen'));
    expect(context.read<BottomNavigationBarProvider>().currentIndex, NavigatorConstants.MAP_TAB);
    expect(parking.toggleCalls, [('Athena', 0)]);
    expect(parking.fetchCalls, 0);
    await tester.tap(find.text('Open Manage Lots'));
    await tester.pumpAndSettle();
    expect(_switch(tester, 'Athena').value, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('blank neighborhoods display under Other without a trailing divider', (tester) async {
    await _showView(tester, _ParkingProvider([_model('Athena', '   ')]));
    expect(find.text('Other'), findsOneWidget);
    expect(find.text('Athena'), findsOneWidget);
    expect(find.byType(Divider), findsNothing);
  });

  testWidgets('Manage Lots selections update the mounted Parking Card and survive reopening', (tester) async {
    final parking = _ParkingProvider([_model('Athena', 'Health Sciences')]);
    await _showView(tester, parking, navigate: true, card: true);
    expect(find.text('No Lots to Display'), findsOneWidget);
    await tester.tap(find.text('Open Manage Lots'));
    await tester.pumpAndSettle();
    await tester.tap(_switchFinder('Athena'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('ATHENA').hitTestable(), findsOneWidget);
    expect(find.text('No Lots to Display'), findsNothing);
    await tester.tap(find.text('Open Manage Lots'));
    await tester.pumpAndSettle();
    expect(_switch(tester, 'Athena').value, isTrue);
    await tester.tap(_switchFinder('Athena'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('No Lots to Display'), findsOneWidget);
    expect(parking.toggleCalls, [('Athena', 0), ('Athena', 1)]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('initial loading shows a spinner', (tester) async {
    await _showView(tester, _ParkingProvider([])..loading = true);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(ListView), findsNothing);
    expect(find.text('No parking structures available.'), findsNothing);
  });

  testWidgets('empty data shows an empty state', (tester) async {
    await _showView(tester, _ParkingProvider([]));
    expect(find.text('No parking structures available.'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(Divider), findsNothing);
  });

  testWidgets('a response containing only non-structures shows an empty state', (tester) async {
    await _showView(tester, _ParkingProvider([_model('Surface', 'North', isStructure: false)]));
    expect(find.text('No parking structures available.'), findsOneWidget);
    expect(find.byType(CupertinoSwitch), findsNothing);
  });

  testWidgets('cached structures remain visible while loading', (tester) async {
    await _showView(tester, _ParkingProvider([_model('Athena', 'Health Sciences')])..loading = true);
    expect(find.text('Athena'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('errors take precedence over loading and Retry reloads through the provider', (tester) async {
    final parking = _ParkingProvider([_model('Athena', 'Health Sciences')])
      ..loading = true
      ..failure = 'Unavailable';
    await _showView(tester, parking);
    expect(find.text('An error occurred, please try again.'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Athena'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(parking.fetchCalls, 1);
    expect(parking.fetchForces, [true]);
    expect(find.text('Retry'), findsNothing);
    expect(find.text('Athena'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rebuilds sections when provider models change', (tester) async {
    final parking = _ParkingProvider([_model('Athena', 'Health Sciences')]);
    await _showView(tester, parking);
    parking.models.add(_model('Hopkins', 'North'));
    parking.notifyListeners();
    await tester.pump();

    expect(find.text('North'), findsOneWidget);
    expect(find.text('Hopkins'), findsOneWidget);
    expect(find.byType(Divider), findsOneWidget);
    expect(_switch(tester, 'Hopkins').value, isFalse);
    expect(tester.takeException(), isNull);
  });
}

Finder _switchFinder(String name) =>
    find.descendant(of: find.byKey(ValueKey(name)), matching: find.byType(CupertinoSwitch));

CupertinoSwitch _switch(WidgetTester tester, String name) => tester.widget<CupertinoSwitch>(_switchFinder(name));

Future<void> _showView(
  WidgetTester tester,
  _ParkingProvider parking, {
  bool navigate = false,
  bool card = false,
  Size size = const Size(400, 900),
  Brightness brightness = Brightness.light,
  TextScaler textScaler = TextScaler.noScaling,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final appBar = CustomAppBar()..changeTitle(RoutePaths.MANAGE_PARKING_VIEW);
  final navigation = BottomNavigationBarProvider()
    ..currentIndex = card ? NavigatorConstants.HOME_TAB : NavigatorConstants.MAP_TAB;
  final cards = CardsDataProvider();
  if (card) {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final interval = VisibilityDetectorController.instance.updateInterval;
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    addTearDown(() => VisibilityDetectorController.instance.updateInterval = interval);
  }
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    parking.dispose();
    appBar.dispose();
    navigation.dispose();
    cards.dispose();
  });
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ParkingDataProvider>.value(value: parking),
        ChangeNotifierProvider<CustomAppBar>.value(value: appBar),
        ChangeNotifierProvider<BottomNavigationBarProvider>.value(value: navigation),
        ChangeNotifierProvider<CardsDataProvider>.value(value: cards),
      ],
      child: RepaintBoundary(
        key: const ValueKey('parking-preview'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: textScaler),
            child: child!,
          ),
          theme: ThemeData(
            useMaterial3: false,
            brightness: brightness,
            fontFamily: 'Brix Sans',
            textTheme: TextTheme(
              titleLarge: cardTitleStyleLight,
              titleMedium: titleMediumLight,
              titleSmall: titleSmallLight,
              bodyMedium: brightness == Brightness.dark ? bodyMediumDark : bodyMediumLight,
              labelLarge: labelLargeStyleLight,
            ),
          ),
          home: navigate ? _navigationHome('Previous screen', card: card) : ManageParkingView(),
          onGenerateRoute: (settings) => settings.name == RoutePaths.BOTTOM_NAVIGATION_BAR
              ? MaterialPageRoute(
                  settings: settings,
                  builder: (_) => _navigationHome('Home', card: card),
                )
              : app_router.Router.generateRoute(settings),
        ),
      ),
    ),
  );
  await tester.pump();
}

Widget _navigationHome(String label, {bool card = false}) => Builder(
  builder: (context) => Scaffold(
    body: SingleChildScrollView(
      child: Column(
        children: [
          Text(label),
          TextButton(
            onPressed: () => Navigator.pushNamed(context, RoutePaths.MANAGE_PARKING_VIEW),
            child: const Text('Open Manage Lots'),
          ),
          if (card) Padding(padding: const EdgeInsets.all(8), child: ParkingCard()),
        ],
      ),
    ),
  ),
);

class _ParkingProvider extends ParkingDataProvider {
  _ParkingProvider(this.models) : states = {for (final model in models) model.locationName: false};

  final List<ParkingModel> models;
  final Map<String, bool> states;
  bool loading = false;
  String? failure;
  int fetchCalls = 0;
  final fetchForces = <bool>[];
  final toggleCalls = <(String, int)>[];

  @override
  DateTime get lastUpdated => DateTime.now();

  @override
  Future<void> refreshParkingLots({bool silent = false, bool force = false}) async {}

  @override
  void toggleLot(String location, int numSelected) {
    toggleCalls.add((location, numSelected));
    states[location] = !(states[location] ?? false);
    notifyListeners();
  }

  @override
  bool get isLoading => loading;

  @override
  String? get error => failure;

  @override
  Future<void> fetchParkingData({bool force = false}) async {
    fetchCalls++;
    fetchForces.add(force);
    loading = false;
    failure = null;
    notifyListeners();
  }

  @override
  List<ParkingModel> get parkingModels => models;

  @override
  Map<String, bool> get parkingViewState => states;
}

ParkingModel _model(String name, String neighborhood, {bool isStructure = true}) => ParkingModel(
  locationId: name,
  locationName: name,
  neighborhood: neighborhood,
  isStructure: isStructure,
  locationContext: neighborhood,
  locationProvider: 'Indect',
  availability: {},
);
