import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_viewport.dart';
import 'dart:ui' show SemanticsAction;

import 'package:campus_mobile_experimental/ui/esrimap/esrimap.dart' show buildEsriMapViewport, buildEsriMapControls;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
      return const ColoredBox(color: Colors.blue, child: SizedBox.expand());
    },
  );

  @override
  void dispose() {
    widget.probe.disposals++;
    super.dispose();
  }
}

Widget _buildApp(
  _MapProbe probe, {
  bool isActiveTab = true,
  bool isLoading = false,
  String? errorMessage,
  bool isRetryPending = false,
  VoidCallback? onRetry,
}) => MaterialApp(
  home: Scaffold(
    body: IndexedStack(
      index: isActiveTab ? 1 : 0,
      sizing: StackFit.expand,
      children: [
        const SizedBox.expand(child: Text('Home')),
        Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: Semantics(
                label: 'Interactive 2D Campus Map',
                child: EsriMapViewport(
                  key: const ValueKey('viewport'),
                  mapBuilder: (_) => _FakeMap(probe),
                  isLoading: isLoading,
                  errorMessage: errorMessage,
                  onRetry: onRetry ?? () {},
                  isRetryPending: isRetryPending,
                  isActiveTab: isActiveTab,
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  ),
);

void main() {
  testWidgets('defers map creation until the next frame at both viewport sizes', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));

    for (final size in [const Size(320, 568), const Size(430, 932)]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.binding.setSurfaceSize(size);
      final probe = _MapProbe();

      await tester.pumpWidget(_buildApp(probe));

      expect(probe.creations, 0, reason: 'The first frame must reserve bounds without creating the map.');
      expect(tester.getSize(find.byType(EsriMapViewport)), size);

      await tester.pump();

      expect(probe.creations, 1);
      expect(find.byType(_FakeMap), findsOneWidget);
      await tester.pump();
      expect(probe.creations, 1, reason: 'Later frames must not recreate the map.');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('passes tight local bounds through the integrated wrapper and retains state across tabs', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    // The viewport is deliberately smaller than the screen to detect screen-size assumptions.
    await tester.binding.setSurfaceSize(const Size(500, 1000));
    final probe = _MapProbe();

    Widget app(Size size, bool active) => Center(
      child: SizedBox.fromSize(
        size: size,
        child: _buildApp(probe, isActiveTab: active),
      ),
    );

    await tester.pumpWidget(app(const Size(320, 568), false));
    await tester.pump();

    expect(probe.creations, 1, reason: 'The map must initialize while Home is selected.');
    expect(probe.constraints, BoxConstraints.tight(const Size(320, 568)));
    final originalState = probe.state;

    for (final active in [true, false, true]) {
      await tester.pumpWidget(app(const Size(320, 568), active));
      expect(probe.state, same(originalState));
      expect(probe.creations, 1);
      expect(probe.disposals, 0);
      expect(tester.takeException(), isNull, reason: 'Positioned.fill must be a direct Stack child.');
    }

    await tester.pumpWidget(app(const Size(430, 932), true));
    expect(probe.constraints, BoxConstraints.tight(const Size(430, 932)));
    expect(probe.state, same(originalState));
    expect(probe.creations, 1);
  });

  testWidgets('announces loading without a visible spinner only on an active unready Map tab', (tester) async {
    final probe = _MapProbe();
    await tester.pumpWidget(_buildApp(probe, isActiveTab: false, isLoading: true));
    await tester.pump();
    final originalState = probe.state;

    expect(find.byType(CircularProgressIndicator, skipOffstage: false), findsNothing);

    await tester.pumpWidget(_buildApp(probe, isLoading: true));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    final loadingFeedback = find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.label == 'Loading map',
    );
    expect(loadingFeedback, findsOneWidget);
    expect(tester.widget<Semantics>(loadingFeedback).properties.liveRegion, isTrue);
    expect(probe.state, same(originalState));

    await tester.pumpWidget(_buildApp(probe));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(loadingFeedback, findsNothing);
    expect(probe.state, same(originalState));
    expect(probe.creations, 1);
    expect(probe.disposals, 0);
  });

  testWidgets('initial loading reserves the map before deferred mounting without painting a spinner', (tester) async {
    final probe = _MapProbe();
    await tester.pumpWidget(_buildApp(probe, isLoading: true));
    expect(probe.creations, 0);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    final size = tester.getSize(find.byType(EsriMapViewport));
    expect(size.width, greaterThan(0));
    expect(size.height, greaterThan(0));

    await tester.pump();
    expect(probe.creations, 1);
    expect(probe.constraints, BoxConstraints.tight(size));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('overlays errors and disables pending retries without replacing the map', (tester) async {
    final probe = _MapProbe();
    var retries = 0;
    const error = 'Map could not load.';

    Widget app({bool active = true, bool pending = false, String? message = error}) => _buildApp(
      probe,
      isActiveTab: active,
      isLoading: true,
      errorMessage: message,
      isRetryPending: pending,
      onRetry: () => retries++,
    );

    await tester.pumpWidget(app(active: false));
    await tester.pump();
    final originalState = probe.state;
    expect(find.text(error, skipOffstage: false), findsNothing);

    await tester.pumpWidget(app());
    expect(find.text(error), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'An error must take precedence over loading.');
    expect(find.byType(_FakeMap), findsOneWidget);
    expect(probe.state, same(originalState));

    final reloadFinder = find.widgetWithText(ElevatedButton, 'Reload');
    expect(reloadFinder, findsOneWidget);
    await tester.tap(reloadFinder);
    expect(retries, 1);

    await tester.pumpWidget(app(pending: true));
    expect(tester.widget<ElevatedButton>(reloadFinder).onPressed, isNull);
    await tester.tap(reloadFinder);
    await tester.tap(reloadFinder);
    expect(retries, 1);
    expect(probe.state, same(originalState));

    await tester.pumpWidget(app());
    expect(tester.widget<ElevatedButton>(reloadFinder).onPressed, isNotNull);
    await tester.tap(reloadFinder);
    expect(retries, 2);

    await tester.pumpWidget(app(message: null));
    expect(find.text(error), findsNothing);
    expect(probe.state, same(originalState));
    expect(probe.creations, 1);
    expect(probe.disposals, 0);
  });

  testWidgets('removal before the deferred frame never creates a map child', (tester) async {
    final removedProbe = _MapProbe();
    await tester.pumpWidget(_buildApp(removedProbe));
    expect(removedProbe.creations, 0);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    expect(removedProbe.creations, 0);
    expect(removedProbe.disposals, 0);
    expect(tester.takeException(), isNull);

    final replacementProbe = _MapProbe();
    await tester.pumpWidget(_buildApp(replacementProbe));
    expect(replacementProbe.creations, 0);
    await tester.pump();
    expect(replacementProbe.creations, 1);
    expect(removedProbe.creations, 0);
    expect(tester.takeException(), isNull);
  });

  group('Esri native input guards', () {
    testWidgets('viewport blocks map gestures until attached and ready while retaining its child', (tester) async {
      final probe = _MapProbe();
      var taps = 0;
      var pointerDowns = 0;
      Widget app({bool attached = true, bool loading = false, String? error}) => MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              buildEsriMapViewport(
                mapBuilder: (_) => GestureDetector(onTap: () => taps++, child: _FakeMap(probe)),
                sceneIndex: 0,
                onPointerDown: (_) => pointerDowns++,
                errorMessage: error,
                onRetry: () {},
                isActiveTab: true,
                isMapAttached: attached,
                isLoading: loading,
              ),
            ],
          ),
        ),
      );

      await tester.pumpWidget(app(attached: false));
      await tester.pump();
      final original = probe.state;
      Future<void> tapMap() => tester.tapAt(tester.getTopLeft(find.byType(_FakeMap)) + const Offset(10, 10));
      await tapMap();
      expect(taps, 0);
      expect(pointerDowns, 0);

      await tester.pumpWidget(app(loading: true));
      await tapMap();
      expect(taps, 0);
      expect(pointerDowns, 0);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.pumpWidget(app(error: 'Startup failed'));
      await tapMap();
      expect(taps, 0);
      expect(probe.state, same(original));
      await tester.pumpWidget(app());
      await tapMap();
      expect(taps, 1);
      expect(pointerDowns, 1);
      expect(probe.creations, 1);
      expect(probe.disposals, 0);
    });

    testWidgets('disabled map controls reject taps, keyboard focus, and semantic actions then recover', (tester) async {
      final semantics = tester.ensureSemantics();
      final focus = FocusNode();
      addTearDown(focus.dispose);
      var presses = 0;
      Widget app(bool enabled) => MaterialApp(
        home: Scaffold(
          body: buildEsriMapControls(
            enabled: enabled,
            child: Column(
              children: [
                ElevatedButton(onPressed: () => presses++, child: const Text('Move map')),
                TextField(focusNode: focus),
              ],
            ),
          ),
        ),
      );
      final button = find.widgetWithText(ElevatedButton, 'Move map');
      await tester.pumpWidget(app(true));
      await tester.tap(button);
      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(presses, 1);
      expect(focus.hasFocus, isTrue);

      await tester.pumpWidget(app(false));
      expect(focus.hasFocus, isFalse);
      expect(tester.getSemantics(button).getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
      await tester.tap(button, warnIfMissed: false);
      await tester.tap(find.byType(TextField), warnIfMissed: false);
      await tester.pump();
      expect(presses, 1);
      expect(focus.hasFocus, isFalse);
      focus.requestFocus();
      await tester.pump();
      expect(focus.hasFocus, isFalse);

      await tester.pumpWidget(app(true));
      await tester.tap(button);
      expect(presses, 2);
      expect(tester.getSemantics(button).getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      semantics.dispose();
    });
  });

  group('Esri screen viewport integration', () {
    testWidgets('screen defers map mounting at both screen sizes below surrounding chrome', (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final size in [const Size(320, 568), const Size(430, 932)]) {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.binding.setSurfaceSize(size);
        final probe = _MapProbe();

        await tester.pumpWidget(_buildScreenApp(probe));
        expect(probe.creations, 0);
        final availableSize = tester.getSize(find.byKey(const Key('screen_viewport')));
        expect(availableSize.height, lessThan(size.height));

        await tester.pump();
        expect(probe.creations, 1);
        expect(tester.getSize(find.byType(_FakeMap)), availableSize);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('screen gives the map and both scene slots tight local viewport bounds', (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(430, 932));
      final mapProbe = _MapProbe();
      final buildingProbe = _MapProbe();
      final droneProbe = _MapProbe();

      await tester.pumpWidget(
        _buildScreenApp(mapProbe, scene3D: _FakeMap(buildingProbe), sceneDrone: _FakeMap(droneProbe)),
      );
      await tester.pump();

      final availableSize = tester.getSize(find.byKey(const Key('screen_viewport')));
      for (final probe in [mapProbe, buildingProbe, droneProbe]) {
        expect(probe.constraints, BoxConstraints.tight(availableSize));
        expect(probe.creations, 1);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('screen mounts the map behind an initial error and retains it during Reload', (tester) async {
      final probe = _MapProbe();
      var retries = 0;
      const error = 'Network error. Please try again.';
      Widget app(String? message) => _buildScreenApp(probe, errorMessage: message, onRetry: () => retries++);

      await tester.pumpWidget(app(error));
      expect(probe.creations, 0);
      await tester.pump();
      expect(probe.creations, 1);
      final originalState = probe.state;
      expect(find.byType(_FakeMap), findsOneWidget);
      expect(find.text(error), findsOneWidget);

      await tester.tap(find.widgetWithText(ElevatedButton, 'Reload'));
      expect(retries, 1);
      await tester.pumpWidget(app(null));
      expect(probe.state, same(originalState));
      expect(probe.creations, 1);
      expect(probe.disposals, 0);
      expect(find.text(error), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('screen keeps one map state across tabs, errors, and keyboard resizing', (tester) async {
      final probe = _MapProbe();
      Widget app({bool active = true, String? error, double keyboard = 0}) =>
          _buildScreenApp(probe, isActiveTab: active, errorMessage: error, keyboardInset: keyboard);

      await tester.pumpWidget(app(active: false));
      await tester.pump();
      final originalState = probe.state;
      expect(probe.creations, 1);

      for (final active in [true, false, true]) {
        await tester.pumpWidget(app(active: active));
        expect(probe.state, same(originalState));
        expect(probe.disposals, 0);
      }

      await tester.pumpWidget(app(error: 'Network error. Please try again.'));
      expect(probe.disposals, 0);
      expect(probe.state, same(originalState));
      await tester.pumpWidget(app(keyboard: 160));
      final availableSize = tester.getSize(find.byKey(const Key('screen_viewport')));
      expect(probe.constraints, BoxConstraints.tight(availableSize));
      expect(probe.state, same(originalState));
      expect(probe.creations, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('screen retains map semantics and pointer listener beneath controls and panels on error', (
      tester,
    ) async {
      final probe = _MapProbe();
      var pointerDowns = 0;
      var mapTaps = 0;
      var controlTaps = 0;
      void onPointerDown(PointerDownEvent event) => pointerDowns++;
      Widget app(String? error) => _buildScreenApp(
        probe,
        errorMessage: error,
        onPointerDown: onPointerDown,
        onMapTap: () => mapTaps++,
        onControlTap: () => controlTaps++,
      );
      Finder mapSemantics() => find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == 'Interactive 2D Campus Map',
      );

      await tester.pumpWidget(app(null));
      await tester.pump();
      await tester.tap(find.byType(_FakeMap));
      expect(pointerDowns, 1);
      expect(mapTaps, 1);
      final originalState = probe.state;

      await tester.pumpWidget(app('Network error. Please try again.'));
      expect(mapSemantics(), findsOneWidget);
      final semantics = tester.widget<Semantics>(mapSemantics());
      expect(semantics.properties.hint, 'Double tap and hold, then drag to pan. Pinch to zoom.');
      final listener = tester.widget<Listener>(
        find.descendant(
          of: mapSemantics(),
          matching: find.byWidgetPredicate((widget) => widget is Listener && widget.onPointerDown == onPointerDown),
        ),
      );
      expect(listener.onPointerDown, same(onPointerDown));
      expect(probe.state, same(originalState));

      await tester.tap(find.byKey(const Key('screen_controls')));
      expect(controlTaps, 1, reason: 'Controls must remain above the viewport feedback.');
      expect(find.text('Results panel'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

Widget _buildScreenApp(
  _MapProbe probe, {
  bool isActiveTab = true,
  String? errorMessage,
  VoidCallback? onRetry,
  void Function(PointerDownEvent)? onPointerDown,
  VoidCallback? onMapTap,
  VoidCallback? onControlTap,
  Widget? scene3D,
  Widget? sceneDrone,
  double keyboardInset = 0,
}) => MaterialApp(
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(viewInsets: EdgeInsets.only(bottom: keyboardInset)),
      child: Scaffold(
        appBar: AppBar(toolbarHeight: 57),
        body: IndexedStack(
          key: const Key('screen_viewport'),
          index: isActiveTab ? 1 : 0,
          sizing: StackFit.expand,
          children: [
            const SizedBox.expand(child: Text('Home')),
            Stack(
              children: [
                buildEsriMapViewport(
                  mapBuilder: (_) => GestureDetector(onTap: onMapTap, child: _FakeMap(probe)),
                  sceneIndex: 0,
                  scene3D: scene3D,
                  sceneDrone: sceneDrone,
                  onPointerDown: onPointerDown ?? (_) {},
                  errorMessage: errorMessage,
                  onRetry: onRetry ?? () {},
                  isActiveTab: isActiveTab,
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: TextButton(
                    key: const Key('screen_controls'),
                    onPressed: onControlTap ?? () {},
                    child: const Text('Map controls'),
                  ),
                ),
                const Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: SizedBox(height: 40, child: Text('Results panel')),
                ),
              ],
            ),
          ],
        ),
        bottomNavigationBar: const SizedBox(height: 73),
      ),
    ),
  ),
);
