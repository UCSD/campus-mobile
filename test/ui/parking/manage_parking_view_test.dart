import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/models/parking.dart';
import 'package:campus_mobile_experimental/core/providers/parking.dart';
import 'package:campus_mobile_experimental/ui/navigator/top.dart';
import 'package:campus_mobile_experimental/ui/parking/manage_parking_view.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  setUpAll(() async {
    final fonts = FontLoader('Brix Sans')
      ..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansMedium.otf'))
      ..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansBold.otf'));
    await fonts.load();
  });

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

Future<void> _showView(WidgetTester tester, _ParkingProvider parking) async {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final appBar = CustomAppBar()..changeTitle(RoutePaths.MANAGE_PARKING_VIEW);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    parking.dispose();
    appBar.dispose();
  });
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ParkingDataProvider>.value(value: parking),
        ChangeNotifierProvider<CustomAppBar>.value(value: appBar),
      ],
      child: MaterialApp(
        theme: ThemeData(
          useMaterial3: false,
          fontFamily: 'Brix Sans',
          textTheme: TextTheme(bodyMedium: bodyMediumLight),
        ),
        home: ManageParkingView(),
      ),
    ),
  );
  await tester.pump();
}

class _ParkingProvider extends ParkingDataProvider {
  _ParkingProvider(this.models) : states = {for (final model in models) model.locationName: false};

  final List<ParkingModel> models;
  final Map<String, bool> states;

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
