import 'package:campus_mobile_experimental/core/models/esri_map_models/map_search_result.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_callout_content.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('long callout content stays finite within native bitmap bounds in both themes and large text', (
    tester,
  ) async {
    const name = 'A campus landmark with a long descriptive name and additional location details';
    const result = MapSearchResult(
      name: name,
      subtitle: 'Campus landmark',
      latitude: 32.88,
      longitude: -117.23,
      source: MapSearchSource.poi,
    );
    for (final brightness in Brightness.values) {
      for (final textScale in [1.0, 2.0]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
              child: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 240,
                    child: EsriMapCalloutContent(
                      result: result,
                      detail: 'Additional descriptive location information',
                      isDark: brightness == Brightness.dark,
                      diningModels: const [],
                      parkingModels: const [],
                      availabilityModels: const [],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final size = tester.getSize(find.byType(EsriMapCalloutContent));
        expect(size.width, lessThanOrEqualTo(240));
        expect(size.height.isFinite, isTrue);
        expect(find.text(name), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    }
  });
}
