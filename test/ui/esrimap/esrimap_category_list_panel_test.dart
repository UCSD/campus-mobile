import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_search_category.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/map_search_result.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_category_list_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _visibleHall = MapSearchResult(
  name: 'Visible Hall',
  subtitle: '',
  latitude: 32.87900841,
  longitude: -117.24134634,
  source: MapSearchSource.building,
);

const _offscreenHallA = MapSearchResult(
  name: 'Offscreen Hall A',
  subtitle: '',
  latitude: 32.8861,
  longitude: -117.2462,
  source: MapSearchSource.building,
);

const _offscreenHallB = MapSearchResult(
  name: 'Offscreen Hall B',
  subtitle: '',
  latitude: 32.8903,
  longitude: -117.2504,
  source: MapSearchSource.building,
);

Future<void> _pumpPanel(
  WidgetTester tester, {
  required DraggableScrollableController controller,
  required List<MapSearchResult> allCategoryResults,
  required List<MapSearchResult> viewportResults,
  (double, double)? userLocation,
  VoidCallback? onSeeAllResults,
  void Function(MapSearchResult result)? onSelectResult,
}) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: EsriMapCategoryListPanel(
          controller: controller,
          activeCategory: const EsriSearchCategory(
            label: 'Lecture Halls',
            icon: Icons.school,
            poiClassValue: 'Lecture Halls',
          ),
          allCategoryResults: allCategoryResults,
          viewportResults: viewportResults,
          userLocation: userLocation,
          onClearSearch: () {},
          onSeeAllResults: onSeeAllResults ?? () {},
          onSelectResult: onSelectResult ?? (_) {},
          iconForResult: (result) => Icons.school,
        ),
      ),
    ),
  );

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

  testWidgets('header shows bare count without See more results when all results are in view', (tester) async {
    final controller = DraggableScrollableController();
    addTearDown(controller.dispose);

    await _pumpPanel(
      tester,
      controller: controller,
      allCategoryResults: const [_visibleHall, _offscreenHallA],
      viewportResults: const [_visibleHall, _offscreenHallA],
    );

    expect(find.text('Lecture Halls - 2 in view'), findsOneWidget);
    expect(find.text('See more results'), findsNothing);
  });

  testWidgets('header shows visible of total and See more results when results are off-screen', (tester) async {
    final controller = DraggableScrollableController();
    addTearDown(controller.dispose);
    var seeAllTaps = 0;

    await _pumpPanel(
      tester,
      controller: controller,
      allCategoryResults: const [_visibleHall, _offscreenHallA, _offscreenHallB],
      viewportResults: const [_visibleHall],
      onSeeAllResults: () => seeAllTaps++,
    );

    expect(find.text('Lecture Halls - 1 of 3 in view'), findsOneWidget);
    expect(find.text('See more results'), findsOneWidget);
    await tester.tap(find.text('See more results'));
    expect(seeAllTaps, 1);
  });

  testWidgets('header shows None in view and See more results when viewport is empty', (tester) async {
    final controller = DraggableScrollableController();
    addTearDown(controller.dispose);

    await _pumpPanel(
      tester,
      controller: controller,
      allCategoryResults: const [_offscreenHallA],
      viewportResults: const [],
    );

    expect(find.text('Lecture Halls - None in view'), findsOneWidget);
    expect(find.text('See more results'), findsOneWidget);
  });
}
