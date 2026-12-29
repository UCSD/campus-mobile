import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/models/dining.dart' as dining;
import 'package:campus_mobile_experimental/core/models/location.dart';
import 'package:campus_mobile_experimental/core/providers/dining.dart';
import 'package:campus_mobile_experimental/ui/dining/dining_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  for (final brightness in Brightness.values) {
    for (final width in [320.0, 390.0]) {
      testWidgets('last dining directions clears filter at $width in ${brightness.name}', (tester) async {
        tester.view.physicalSize = Size(width, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          ChangeNotifierProvider<DiningDataProvider>(
            create: (_) => _Dining(),
            child: MaterialApp(
              theme: brightness == Brightness.dark ? campusMobileDarkTheme : campusMobileLightTheme,
              home: const DiningList(showSearch: true),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.drag(find.byType(ListView), const Offset(0, -5000));
        await tester.pumpAndSettle();
        final row = find.ancestor(of: find.text('Dining 19'), matching: find.byType(ListTile));
        final directions = find.descendant(of: row, matching: find.byType(TextButton));
        final filter = tester.getRect(find.byType(FloatingActionButton));
        expect(tester.getRect(directions).bottom, lessThan(filter.top));
        expect(directions.hitTestable(), findsOneWidget);
        expect(tester.widget<TextButton>(directions).onPressed, isNotNull);
        expect(tester.takeException(), isNull);
      });
    }
  }
}

class _Dining extends DiningDataProvider {
  @override
  List<dining.DiningModel> get filteredDiningModels => List.generate(
    20,
    (i) => dining.DiningModel(
      address: '',
      description: '',
      location: '',
      name: 'Dining $i',
      paymentFilterTypes: '',
      paymentOptions: [],
      regularHours: dining.RegularHours(),
      tel: '',
      coordinates: Coordinates(lat: 32.88, lon: -117.23),
    ),
  );
}
