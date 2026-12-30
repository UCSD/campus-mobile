import 'dart:convert';
import 'dart:io';
import 'dart:ui' show SemanticsAction;
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/campus_points_controller.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_basemaps.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_config.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_runtime_controls.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_campus_points_panel.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_fab.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_layers_panel.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_scale_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

EsriMapConfig configuration() {
  final json = jsonDecode(File('assets/esri_map_assets/mapConfig.json').readAsStringSync()) as Map<String, dynamic>;
  for (final group in ['basemaps', 'layers']) {
    for (final entry in (json[group] as Map).values) {
      entry['thumbnailAsset'] = 'assets/esri_map_assets/default-thumbnail.png';
    }
  }
  return EsriMapConfig.fromJson(json);
}

Widget layers({
  VoidCallback? onToggle,
  EsriMapRuntimeControls controls = const EsriMapRuntimeControls(),
  Map<String, bool> loading = const {},
}) => EsriMapLayersPanel(
  config: configuration(),
  currentBasemapType: BasemapType.defaultMap,
  currentSceneKey: 'default',
  layerVisible: const {},
  layerLoading: loading,
  onSwitchBasemap: (_) {},
  onSetSceneMode: (_) {},
  onToggleLayer: (_) {},
  onClose: () {},
  onToggleCampusPoints: onToggle,
  campusPointsEnabled: true,
  runtimeControls: controls,
);

Widget panel({
  String selected = 'pointsOfInterest',
  bool loading = false,
  bool error = false,
  bool empty = false,
  ValueChanged<String>? onSelected,
  VoidCallback? onClose,
  VoidCallback? onRetry,
}) => EsriCampusPointsPanel(
  entries: availableCampusPointEntries(configuration(), const EsriMapRuntimeControls()),
  selectedKey: selected,
  onSelected: onSelected ?? (_) {},
  onClose: onClose ?? () {},
  onRetry: onRetry ?? () {},
  loading: loading,
  error: error,
  empty: empty,
);

void main() {
  testWidgets('map panel loading indicators match the actual app theme accent', (tester) async {
    for (final theme in [campusMobileLightTheme, campusMobileDarkTheme]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          themeAnimationDuration: Duration.zero,
          home: Scaffold(
            body: Stack(
              children: [
                layers(loading: const {'tritonTransit': true}),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      final spinner = tester.widget<CircularProgressIndicator>(find.byType(CircularProgressIndicator));
      expect(spinner.color, theme.brightness == Brightness.dark ? const Color(0xFFFFCD00) : Colors.lightBlue[300]);
      expect(spinner.strokeWidth, 2);
      expect(tester.getSize(find.byType(CircularProgressIndicator)), const Size(26, 26));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('actual app themes keep the compact panel readable and aligned', (tester) async {
    for (final theme in [campusMobileLightTheme, campusMobileDarkTheme]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(body: Center(child: panel())),
        ),
      );
      await tester.pumpAndSettle();
      final isDark = theme.brightness == Brightness.dark;
      final foreground = isDark ? Colors.white : Colors.grey[900]!;
      final labels = ['Points of Interest', 'Useful Points', 'Academic Points', 'Student Resident Points'];
      final positions = labels.map((label) => tester.getTopLeft(find.text(label)).dx).toList();
      expect(positions.every((x) => x == positions.first), isTrue);
      for (final label in ['Campus Points', ...labels]) {
        expect(tester.widget<Text>(find.text(label)).style!.color, foreground);
      }
      expect(find.text('Show on map'), findsNothing);
      expect(find.text('One point layer at a time'), findsNothing);
      expect(tester.getSize(find.byType(EsriCampusPointsPanel)).width, 240);
      expect(tester.getSize(find.byType(EsriCampusPointsPanel)).height, lessThanOrEqualTo(275));
      final radio = tester.widget<RadioListTile<String>>(find.byKey(const ValueKey('campus_points_pointsOfInterest')));
      expect(
        radio.fillColor!.resolve({WidgetState.selected}),
        isDark ? const Color(0xFFFFCD00) : const Color(0xFF00629B),
      );
      expect(radio.fillColor!.resolve({}), isDark ? Colors.white60 : Colors.black54);
      expect(tester.takeException(), isNull);
    }
  });

  test('availability follows stable order and runtime layer controls', () {
    final config = configuration();
    expect(
      availableCampusPointEntries(config, const EsriMapRuntimeControls()).map((e) => e.key),
      CampusPointsController.categoryKeys,
    );
    expect(
      availableCampusPointEntries(
        config,
        const EsriMapRuntimeControls(layers: {'pointsOfInterest': false, 'academicPoints': false}),
      ).map((e) => e.key),
      ['usefulPoints', 'studentResidentPoints'],
    );
    expect(availableCampusPointEntries(config, const EsriMapRuntimeControls(operationalLayersEnabled: false)), isEmpty);
  });

  testWidgets('Map Details consolidates points and retains existing detail order', (tester) async {
    var toggles = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(children: [layers(onToggle: () => toggles++)]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Map Points'), findsNothing);
    expect(find.text('Map Details'), findsOneWidget);
    for (final name in ['Points of Interest', 'Useful Points', 'Academic Points', 'Student Resident Points']) {
      expect(find.text(name), findsNothing);
    }
    final positions = [
      'Transit',
      'Districts',
      'Construction',
      'Campus Points',
    ].map((name) => tester.getTopLeft(find.text(name)).dx).toList();
    expect(positions, orderedEquals([...positions]..sort()));
    await tester.tap(find.text('Campus Points'));
    expect(toggles, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('controls omit Campus Points when no category is available', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              layers(
                onToggle: () {},
                controls: EsriMapRuntimeControls(
                  layers: {for (final key in CampusPointsController.categoryKeys) key: false},
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Campus Points'), findsNothing);
    expect(find.text('Transit'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('radio choices switch one category without closing', (tester) async {
    final semantics = tester.ensureSemantics();
    var selected = 'pointsOfInterest';
    var closes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: StatefulBuilder(
              builder: (context, setState) => panel(
                selected: selected,
                onSelected: (key) => setState(() => selected = key),
                onClose: () => closes++,
              ),
            ),
          ),
        ),
      ),
    );
    expect(
      tester.widgetList<RadioListTile<String>>(find.byType(RadioListTile<String>)).where((r) => r.selected),
      hasLength(1),
    );
    await tester.tap(find.text('Academic Points'));
    await tester.pump();
    expect(selected, 'academicPoints');
    expect(closes, 0);
    expect(
      tester
          .widgetList<RadioListTile<String>>(find.byType(RadioListTile<String>))
          .where((r) => r.selected)
          .single
          .value,
      'academicPoints',
    );
    expect(find.bySemanticsLabel('Academic Points'), findsWidgets);
    for (final icon in tester.widgetList<Icon>(
      find.descendant(of: find.byType(CircleAvatar), matching: find.byType(Icon)),
    )) {
      expect(icon.color, Colors.white);
    }
    await tester.tap(find.byTooltip('Close Campus Points'));
    expect(closes, 1);
    semantics.dispose();
  });

  testWidgets('loading, empty, and retry remain usable without losing selection', (tester) async {
    var retry = 0;
    Future<void> pump({bool loading = false, bool error = false, bool empty = false}) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: panel(
              selected: 'usefulPoints',
              loading: loading,
              error: error,
              empty: empty,
              onRetry: () => retry++,
            ),
          ),
        ),
      ),
    );
    await pump(loading: true);
    expect(find.text('Loading points…'), findsOneWidget);
    expect(find.byType(RadioListTile<String>), findsNWidgets(4));
    await pump(empty: true);
    expect(find.text('No points found'), findsOneWidget);
    await pump(error: true);
    await tester.tap(find.text('Retry'));
    expect(retry, 1);
    expect(
      tester
          .widgetList<RadioListTile<String>>(find.byType(RadioListTile<String>))
          .where((r) => r.selected)
          .single
          .value,
      'usefulPoints',
    );
  });

  testWidgets('short phones, large text, and both themes keep the chooser inside the map', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final size in [const Size(320, 568), const Size(430, 932)]) {
      for (final brightness in Brightness.values) {
        for (final hasTransit in [false, true]) {
          await tester.binding.setSurfaceSize(size);
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(brightness: brightness),
              home: MediaQuery(
                data: MediaQueryData(size: size, textScaler: const TextScaler.linear(2)),
                child: Scaffold(
                  appBar: AppBar(),
                  bottomNavigationBar: const SizedBox(height: 73),
                  body: LayoutBuilder(
                    builder: (context, constraints) => Stack(
                      children: [
                        positionCampusPointsPanel(
                          topPadding: 0,
                          viewport: constraints.biggest,
                          hasTransit: hasTransit,
                          child: panel(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final bounds = tester.getRect(find.byType(EsriCampusPointsPanel));
          expect(bounds.left, 76);
          expect(bounds.top, 56 + 68 + (hasTransit ? 58 : 0));
          expect(bounds.right, lessThanOrEqualTo(size.width - 16));
          expect(bounds.bottom, lessThanOrEqualTo(size.height - 73 - 16));
          await tester.ensureVisible(find.text('Student Resident Points'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(tester.widget<Card>(find.byType(Card)).color!.a, closeTo(0.9, 0.01));
        }
      }
    }
  });

  testWidgets('campus points chip exposes button semantics and tap callback', (tester) async {
    var taps = 0;
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              EsriMapLeftFabCluster(isDark: false, isTransitPanelOpen: false, onMapPointsPressed: () => taps++),
              EsriCampusPointsChip(
                entry: configuration().layers['academicPoints']!,
                suppressed: true,
                onTap: () => taps++,
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Academic Points · Hidden during search'), findsOneWidget);
    final chipSemantics = tester
        .getSemantics(find.bySemanticsLabel('Academic Points \u00b7 Hidden during search'))
        .getSemanticsData();
    expect(chipSemantics.flagsCollection.isButton, isTrue);
    expect(chipSemantics.hasAction(SemanticsAction.tap), isTrue);
    await tester.tap(find.text('Academic Points · Hidden during search'));
    expect(taps, 1);
    await tester.tap(find.bySemanticsLabel('Campus Points'));
    expect(taps, 2);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: EsriCampusPointsChip(entry: configuration().layers['academicPoints']!, suppressed: true)),
      ),
    );
    final disabledSemantics = tester
        .getSemantics(find.bySemanticsLabel('Academic Points \u00b7 Hidden during search'))
        .getSemanticsData();
    expect(disabledSemantics.flagsCollection.isButton, isFalse);
    expect(disabledSemantics.hasAction(SemanticsAction.tap), isFalse);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('long category chip and scale bar do not overlap on small phones or with large text', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(320, 568));
    for (final scale in [38.4, 24000.0, 230000.0]) {
      for (final textScale in [1.0, 2.0]) {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(size: const Size(320, 568), textScaler: TextScaler.linear(textScale)),
              child: Scaffold(
                body: Stack(
                  children: [
                    positionCampusPointsChip(
                      viewport: const Size(320, 568),
                      entry: configuration().layers['studentResidentPoints']!,
                      suppressed: false,
                      textScale: textScale,
                    ),
                    Positioned(
                      bottom: 24,
                      right: 16,
                      child: EsriMapScaleBar(scale: scale, isDark: false, autoFade: false),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final chip = tester.getRect(find.byType(EsriCampusPointsChip));
        final bar = tester.getRect(find.byType(EsriMapScaleBar));
        expect(chip.right, lessThanOrEqualTo(bar.left));
        expect(tester.takeException(), isNull);
      }
    }
  });
}
