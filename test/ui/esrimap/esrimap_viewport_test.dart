import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_viewport.dart';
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
      return const ColoredBox(color: Colors.blue);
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

  testWidgets('shows centered accessible loading only on an active unready Map tab', (tester) async {
    final probe = _MapProbe();
    await tester.pumpWidget(_buildApp(probe, isActiveTab: false, isLoading: true));
    await tester.pump();
    final originalState = probe.state;

    expect(find.byType(CircularProgressIndicator, skipOffstage: false), findsNothing);

    await tester.pumpWidget(_buildApp(probe, isLoading: true));
    final indicatorFinder = find.byType(CircularProgressIndicator);
    expect(indicatorFinder, findsOneWidget);
    expect(tester.widget<CircularProgressIndicator>(indicatorFinder).semanticsLabel, 'Loading map');
    expect(tester.getCenter(indicatorFinder), tester.getCenter(find.byType(EsriMapViewport)));
    expect(probe.state, same(originalState));

    await tester.pumpWidget(_buildApp(probe));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(probe.state, same(originalState));
    expect(probe.creations, 1);
    expect(probe.disposals, 0);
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
}
