import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_search_category.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/map_search_result.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_category_list_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('lecture-hall codes remain visible alongside distance and results are selectable', (tester) async {
    final controller = DraggableScrollableController();
    addTearDown(controller.dispose);
    const hall = MapSearchResult(
      name: 'Applied Physics and Mathematics',
      subtitle: 'APM',
      latitude: 32.87900841,
      longitude: -117.24134634,
      source: MapSearchSource.building,
    );
    MapSearchResult? selected;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EsriMapCategoryListPanel(
            controller: controller,
            activeCategory: const EsriSearchCategory(
              label: 'Lecture Halls',
              icon: Icons.school,
              poiClassValue: 'Lecture Halls',
            ),
            allCategoryResults: const [hall],
            viewportResults: const [hall],
            userLocation: (hall.latitude, hall.longitude),
            onClearSearch: () {},
            onSeeAllResults: () {},
            onSelectResult: (result) => selected = result,
            iconForResult: (result) => Icons.school,
          ),
        ),
      ),
    );

    expect(find.text('APM · 0 ft away'), findsOneWidget);
    await tester.tap(find.text(hall.name));
    expect(selected, same(hall));
    expect(tester.takeException(), isNull);
  });
}
