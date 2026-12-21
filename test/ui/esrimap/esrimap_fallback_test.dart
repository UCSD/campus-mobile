import 'dart:async';
import 'package:campus_mobile_experimental/core/models/esri_map_models/map_search_result.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_fallback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

MapSearchResult result(String name) => MapSearchResult(
  name: name,
  subtitle: 'Campus location',
  latitude: 32.88,
  longitude: -117.23,
  source: MapSearchSource.poi,
);

void main() {
  testWidgets('fallback keeps all results and offers external maps and explicit retry on a small screen', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var retries = 0;
    final opened = <MapSearchResult>[];
    final results = List.generate(500, (index) => result('Location $index'));
    await tester.pumpWidget(
      MaterialApp(
        home: EsriMapFallback(
          message: 'Map could not display.',
          initialResults: results,
          search: (_) async => [],
          openExternal: (result) async {
            opened.add(result);
            return true;
          },
          onRetry: () => retries++,
          isRetryPending: false,
        ),
      ),
    );
    expect(tester.widget<ListView>(find.byType(ListView)).childrenDelegate.estimatedChildCount, 500);
    await tester.tap(find.text('Location 0'));
    await tester.pump();
    expect(opened, [results.first]);
    await tester.tap(find.text('Reload map'));
    await tester.pump(const Duration(seconds: 30));
    expect(retries, 1, reason: 'Recovery must be user triggered.');
    expect(tester.takeException(), isNull);
  });

  testWidgets('search failures retain existing results and an external-map failure has usable feedback', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: EsriMapFallback(
          message: 'Map could not display.',
          initialResults: [result('Existing location')],
          search: (_) => Future.error(StateError('offline')),
          openExternal: (_) async => false,
          onRetry: () {},
          isRetryPending: true,
        ),
      ),
    );
    expect(tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'library');
    await tester.tap(find.byTooltip('Search'));
    await tester.pump();
    expect(find.text('Search could not load. Please try again.'), findsOneWidget);
    expect(find.text('Existing location'), findsOneWidget);
    await tester.tap(find.text('Existing location'));
    await tester.pump();
    expect(find.text('Could not open a maps app for this location.'), findsOneWidget);
  });

  testWidgets('changed queries and removed fallbacks cannot publish late search results', (tester) async {
    var pending = Completer<List<MapSearchResult>>();
    final published = <List<MapSearchResult>>[];
    await tester.pumpWidget(
      MaterialApp(
        home: EsriMapFallback(
          message: 'Map could not display.',
          initialResults: [result('Existing location')],
          search: (_) => pending.future,
          openExternal: (_) async => true,
          onRetry: () {},
          isRetryPending: false,
          onResultsChanged: published.add,
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'library');
    await tester.tap(find.byTooltip('Search'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'parking');
    pending.complete([result('Stale library')]);
    await tester.pump();
    expect(find.text('Stale library'), findsNothing);
    expect(find.text('Existing location'), findsOneWidget);
    expect(published, isEmpty);
    pending = Completer<List<MapSearchResult>>();
    await tester.tap(find.byTooltip('Search'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    pending.complete([result('Removed fallback result')]);
    await tester.pump();
    expect(published, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
