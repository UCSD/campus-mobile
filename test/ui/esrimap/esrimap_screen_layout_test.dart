import 'package:campus_mobile_experimental/ui/esrimap/esrimap.dart'
    show buildEsriMapControls, buildEsriMapStack, buildEsriMapViewport;
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_viewport.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('empty detail panel cannot collapse the initial viewport at either phone size', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final size in [const Size(320, 568), const Size(430, 932)]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.binding.setSurfaceSize(size);
      final probe = _MapProbe();

      await tester.pumpWidget(_app(probe));
      final available = tester.getSize(find.byKey(const Key('tab_viewport')));
      expect(available.height, greaterThan(0));
      expect(available.height, lessThan(size.height));
      expect(tester.getSize(find.byType(EsriMapViewport)), available);
      expect(probe.creations, 0);

      await tester.pump();
      expect(probe.creations, 1);
      expect(probe.constraints, BoxConstraints.tight(available));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('map warmed on Home retains full bounds and loading feedback through tab switches', (tester) async {
    final probe = _MapProbe();
    await tester.pumpWidget(_app(probe, active: false, loading: true));
    await tester.pump();
    final available = tester.getSize(find.byKey(const Key('tab_viewport')));
    expect(probe.constraints, BoxConstraints.tight(available));
    expect(find.byType(CircularProgressIndicator, skipOffstage: false), findsNothing);
    final state = probe.state;

    for (final active in [true, false, true]) {
      await tester.pumpWidget(_app(probe, active: active, loading: true));
      expect(probe.state, same(state));
      expect(probe.constraints, BoxConstraints.tight(available));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        find.byWidgetPredicate((widget) => widget is Semantics && widget.properties.label == 'Loading map'),
        active ? findsOneWidget : findsNothing,
      );
    }

    await tester.pumpWidget(_app(probe));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(probe.creations, 1);
    expect(probe.disposals, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('startup error and Reload occupy usable bounds without replacing the map', (tester) async {
    final probe = _MapProbe();
    const error = 'Map could not load. Please try again.';
    var retries = 0;
    await tester.pumpWidget(_app(probe));
    await tester.pump();
    final available = tester.getSize(find.byKey(const Key('tab_viewport')));
    expect(probe.constraints, BoxConstraints.tight(available));
    final state = probe.state;

    await tester.pumpWidget(_app(probe, error: error, onRetry: () => retries++));
    expect(tester.getSize(find.byType(EsriMapViewport)), available);
    expect(find.text(error), findsOneWidget);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Reload'));
    expect(retries, 1);

    await tester.pumpWidget(_app(probe, loading: true));
    expect(find.text(error), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      find.byWidgetPredicate((widget) => widget is Semantics && widget.properties.label == 'Loading map'),
      findsOneWidget,
    );
    expect(probe.state, same(state));
    expect(probe.creations, 1);
    expect(probe.disposals, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('positioned search and map controls remain visible above an empty detail panel', (tester) async {
    final probe = _MapProbe();
    var searchTaps = 0;
    var locationTaps = 0;
    await tester.pumpWidget(_app(probe, onSearch: () => searchTaps++, onLocation: () => locationTaps++));
    await tester.pump();
    final viewport = tester.getRect(find.byKey(const Key('tab_viewport')));
    expect(tester.getSize(find.byType(EsriMapViewport)), viewport.size);
    for (final key in ['search', 'location']) {
      expect(viewport.contains(tester.getCenter(find.byKey(Key(key)))), isTrue);
    }

    await tester.tap(find.byKey(const Key('search')));
    await tester.tap(find.byKey(const Key('location')));
    expect(searchTaps, 1);
    expect(locationTaps, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keyboard resizing and detail transitions preserve a full-sized retained map', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final probe = _MapProbe();
    await tester.pumpWidget(_app(probe));
    await tester.pump();
    final originalSize = tester.getSize(find.byKey(const Key('tab_viewport')));
    expect(probe.constraints, BoxConstraints.tight(originalSize));
    final state = probe.state;

    await tester.pumpWidget(_app(probe, keyboard: 220, detail: true));
    await tester.pump(const Duration(milliseconds: 300));
    final resized = tester.getSize(find.byKey(const Key('tab_viewport')));
    expect(resized.height, lessThan(originalSize.height));
    expect(probe.constraints, BoxConstraints.tight(resized));
    expect(find.text('Selected place'), findsOneWidget);

    await tester.pumpWidget(_app(probe));
    await tester.pump(const Duration(milliseconds: 300));
    expect(probe.constraints, BoxConstraints.tight(originalSize));
    expect(probe.state, same(state));
    expect(probe.creations, 1);
    expect(probe.disposals, 0);
    expect(tester.takeException(), isNull);
  });
}

Widget _app(
  _MapProbe probe, {
  bool active = true,
  bool loading = false,
  String? error,
  VoidCallback? onRetry,
  VoidCallback? onSearch,
  VoidCallback? onLocation,
  double keyboard = 0,
  bool detail = false,
}) => MaterialApp(
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(viewInsets: EdgeInsets.only(bottom: keyboard)),
      child: Scaffold(
        appBar: AppBar(toolbarHeight: 50),
        bottomNavigationBar: const SizedBox(height: 73),
        // Match BottomTabBar's default, loose IndexedStack and the nested map
        // Scaffold. Do not force tight constraints in the test harness.
        body: IndexedStack(
          key: const Key('tab_viewport'),
          index: active ? 1 : 0,
          children: [
            const SizedBox.expand(child: Text('Home')),
            Scaffold(
              body: LayoutBuilder(
                builder: (context, constraints) => buildEsriMapStack(
                  children: [
                    buildEsriMapViewport(
                      mapBuilder: (_) => _FakeMap(probe),
                      sceneIndex: 0,
                      onPointerDown: (_) {},
                      errorMessage: error,
                      onRetry: onRetry ?? () {},
                      isActiveTab: active,
                      isLoading: loading,
                    ),
                    if (error == null) ...[
                      Positioned(
                        top: 8,
                        left: 12,
                        right: 12,
                        child: buildEsriMapControls(
                          enabled: !loading,
                          child: TextButton(
                            key: const Key('search'),
                            onPressed: onSearch ?? () {},
                            child: const Text('Search'),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 100,
                        right: 16,
                        child: buildEsriMapControls(
                          enabled: !loading,
                          child: IconButton(
                            key: const Key('location'),
                            onPressed: onLocation ?? () {},
                            icon: const Icon(Icons.my_location),
                          ),
                        ),
                      ),
                    ],
                    // This non-positioned child exists in the production screen
                    // even without a selected result. It must not size the map.
                    buildEsriMapControls(
                      enabled: !loading && error == null,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        child: detail
                            ? const Align(
                                key: ValueKey('detail'),
                                alignment: Alignment.bottomCenter,
                                child: SizedBox(height: 120, child: Text('Selected place')),
                              )
                            : const SizedBox.shrink(key: ValueKey('empty_detail')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  ),
);

class _MapProbe {
  int creations = 0;
  int disposals = 0;
  BoxConstraints? constraints;
  State<_FakeMap>? state;
}

class _FakeMap extends StatefulWidget {
  const _FakeMap(this.probe);
  final _MapProbe probe;

  @override
  State<_FakeMap> createState() => _FakeMapState();
}

class _FakeMapState extends State<_FakeMap> {
  @override
  void initState() {
    super.initState();
    widget.probe.creations++;
    widget.probe.state = this;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      widget.probe.constraints = constraints;
      return const ColoredBox(color: Colors.blue);
    },
  );

  @override
  void dispose() {
    widget.probe.disposals++;
    super.dispose();
  }
}
