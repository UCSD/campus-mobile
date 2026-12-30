import 'dart:convert';
import 'package:arcgis_maps/arcgis_maps.dart';
import 'package:campus_mobile_experimental/core/services/esri_map_services/esrimap_config_service.dart';
import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/core/providers/bottom_nav.dart';
import 'package:campus_mobile_experimental/ui/navigator/bottom.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_fallback.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_viewport.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_campus_points_panel.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_layers_panel.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_fab.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_callout_content.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_detail_slide_over.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_category_list_panel.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_search_bar.dart';
import 'package:campus_mobile_experimental/main.dart' as app;
import 'package:flutter/gestures.dart' show HitTestResult;
import 'package:flutter/material.dart';
import 'package:flutter_driver/driver_extension.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';

/// Keeps the fixture's cached GPS disable while allowing ordinary app/native networking.
class _SmokeClient extends http.BaseClient {
  _SmokeClient(this.delegate);
  final http.Client delegate;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (request.url.toString() == '${EsriMapConfigService.BASE_URL}/config') {
      return Future.value(http.StreamedResponse(const Stream.empty(), 503));
    }
    return delegate.send(request);
  }
}

Future<String> _inspect(String? command) async {
  ArcGISMapView? view;
  var mapCount = 0;
  var fallback = false;
  Element? navigationHost;
  var startupPending = true;
  EsriCampusPointsPanel? pointsPanel;
  EsriCampusPointsChip? pointsChip;
  EsriMapLayersPanel? layersPanel;
  EsriMapLeftFabCluster? leftControls;
  EsriMapDetailSlideOver? detail;
  EsriMapCategoryListPanel? categoryList;
  EsriMapCategoryListPanel? poiListPanel;
  Element? poiListElement;
  Element? poiScrollElement;
  Element? campusPointsFabElement;
  EsriMapSearchBar? search;
  String? calloutName;
  String? snackbarText;
  bool transitLegendRendered = false;
  final pinActions = <VoidCallback>[];
  void visit(Element element) {
    if (element.widget is ArcGISMapView) {
      view = element.widget as ArcGISMapView;
      mapCount++;
    }
    if (element.widget is EsriMapFallback) fallback = true;
    if (element.widget is BottomTabBar) navigationHost = element;
    if (element.widget case EsriMapViewport viewport) {
      startupPending = viewport.isLoading || viewport.errorMessage != null;
    }
    if (element.widget case EsriCampusPointsPanel panel) pointsPanel = panel;
    if (element.widget case EsriCampusPointsChip chip) pointsChip = chip;
    if (element.widget case EsriMapLayersPanel panel) layersPanel = panel;
    if (element.widget case EsriMapLeftFabCluster cluster) leftControls = cluster;
    if (element.widget case EsriMapCalloutContent callout) calloutName = callout.result.name;
    if (element.widget case EsriMapDetailSlideOver panel) detail = panel;
    if (element.widget case EsriMapCategoryListPanel panel) {
      categoryList = panel;
      if (panel.key == const Key('poi_list_panel')) {
        poiListPanel = panel;
        poiListElement = element;
      }
    }
    if (element.widget.key == const Key('esri_campus_points_fab')) campusPointsFabElement = element;
    if (element.widget case EsriMapSearchBar bar) search = bar;
    if (element.widget case SnackBar snack when snack.content is Text) {
      snackbarText = (snack.content as Text).data;
    }
    if (element.widget case Text text when text.data == 'Transit Routes') transitLegendRendered = true;
    if (element.widget case Semantics node
        when node.properties.label?.startsWith('Map pin: ') == true && node.properties.onTap != null)
      pinActions.add(node.properties.onTap!);
    element.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
  if (poiListElement != null) {
    void findPoiScroll(Element element) {
      if (element.widget is CustomScrollView) {
        poiScrollElement = element;
        return;
      }
      element.visitChildren(findPoiScroll);
    }

    poiListElement!.visitChildren(findPoiScroll);
  }
  if (command == 'close-layers') layersPanel?.onClose();
  if ((command == 'tap-campus-pin' || command == 'tap-map-pin') && pinActions.isNotEmpty) pinActions.first();
  if (command == 'close-detail') detail?.onClose();
  if (command == 'close-category-list') categoryList?.onClearSearch();
  if (command == 'close-poi-list') poiListPanel?.onClearSearch();
  if (command == 'clear-search') search?.onClearSearch();
  if (command == 'submit-search') search?.onPerformSearch(search!.searchController.text);
  if (navigationHost != null && (command == 'map-tab' || command == 'home-tab')) {
    Provider.of<BottomNavigationBarProvider>(navigationHost!, listen: false).currentIndex = command == 'map-tab'
        ? NavigatorConstants.MAP_TAB
        : NavigatorConstants.HOME_TAB;
  }
  var ready = false;
  double? scale;
  int? controllerIdentity;
  final pointCounts = <String, int>{};
  var searchPinCount = 0;
  final mapDiagnostics = <String, dynamic>{};
  if (view != null) {
    final controller = view!.controllerProvider();
    for (final overlay in controller.graphicsOverlays) {
      for (final graphic in overlay.graphics) {
        final key = graphic.attributes['layerKey'];
        if (key is String) pointCounts.update(key, (count) => count + 1, ifAbsent: () => 1);
        if (key == null && graphic.attributes['resultIndex'] != null) searchPinCount++;
      }
    }
    controllerIdentity = identityHashCode(controller);
    final map = controller.arcGISMap;
    mapDiagnostics.addAll({
      'startupPending': startupPending,
      'mapLoad': map?.loadStatus.name,
      'draw': controller.drawStatus.name,
      'nativeScale': controller.scale.isFinite ? controller.scale : null,
      'featureLayers': [
        for (final layer in map?.operationalLayers.whereType<FeatureLayer>() ?? <FeatureLayer>[])
          {
            'name': layer.name,
            'renderer': layer.renderer.runtimeType.toString(),
            'rendererJson': layer.renderer?.toJson(),
            'definitionExpression': layer.definitionExpression,
            'viewStatus': controller.getLayerViewState(layer)?.status.map((status) => status.name).toList(),
            'advancedSymbols': (layer.featureTable is ArcGISFeatureTable)
                ? (layer.featureTable as ArcGISFeatureTable).useAdvancedSymbology
                : null,
          },
      ],
      'baseLoads': [
        for (final layer in map?.basemap?.baseLayers ?? <Layer>[])
          {
            'uri': layer is ArcGISVectorTiledLayer ? layer.uri?.toString() : null,
            'load': layer.loadStatus.name,
            'view': controller.scale.isFinite
                ? controller.getLayerViewState(layer)?.status.map((s) => s.name).toList()
                : null,
            'error': layer.loadError?.message,
          },
      ],
    });
    if (map != null && map.loadStatus == LoadStatus.loaded) {
      ready =
          !startupPending &&
          controller.scale.isFinite &&
          controller.scale > 0 &&
          map.basemap!.baseLayers.isNotEmpty &&
          map.basemap!.baseLayers
              .take(1)
              .every(
                (layer) =>
                    layer.loadStatus == LoadStatus.loaded &&
                    controller.getLayerViewState(layer)?.status.contains(LayerViewStatus.active) == true,
              );
      if (ready) scale = controller.getCurrentViewpoint(ViewpointType.centerAndScale)?.targetScale;
      if (command == 'zoom' && ready) {
        final viewpoint = controller.getCurrentViewpoint(ViewpointType.centerAndScale);
        final center = viewpoint?.targetGeometry;
        if (center is ArcGISPoint)
          controller.setViewpoint(Viewpoint.fromCenter(center, scale: viewpoint!.targetScale * 0.8));
      }
    }
  }

  var leftFabStackingTested = false;
  var leftFabCoveredByPoiList = false;
  var leftFabTapHitsPoiList = false;
  var leftFabTapHitsLeftFab = false;
  if (command == 'check-left-fab-stacking' && poiListPanel?.controller.isAttached == true) {
    await poiListPanel!.controller.animateTo(
      0.9,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
    final fabRender = campusPointsFabElement?.findRenderObject();
    final sheetRender = poiScrollElement?.findRenderObject();
    if (fabRender is RenderBox && sheetRender is RenderBox && fabRender.hasSize && sheetRender.hasSize) {
      final fabRect = fabRender.localToGlobal(Offset.zero) & fabRender.size;
      final sheetRect = sheetRender.localToGlobal(Offset.zero) & sheetRender.size;
      final tapPoint = fabRect.center;
      leftFabCoveredByPoiList = sheetRect.contains(tapPoint);
      if (leftFabCoveredByPoiList) {
        final hitResult = HitTestResult();
        WidgetsBinding.instance.hitTestInView(hitResult, tapPoint, View.of(campusPointsFabElement!).viewId);
        leftFabTapHitsPoiList = hitResult.path.any((entry) => identical(entry.target, sheetRender));
        leftFabTapHitsLeftFab = hitResult.path.any((entry) => identical(entry.target, fabRender));
        leftFabStackingTested = true;
      }
    }
  }

  return jsonEncode({
    'maps': mapCount,
    'ready': ready,
    'fallback': fallback,
    'scale': scale,
    'controllerIdentity': controllerIdentity,
    'pointCounts': pointCounts,
    'pointsSelected': pointsPanel?.selectedKey,
    'pointsLoading': pointsPanel?.loading,
    'pointsError': pointsPanel?.error,
    'pointsEmpty': pointsPanel?.empty,
    'pointsControl': leftControls?.onMapPointsPressed != null,
    'pointsPopup': pointsPanel != null,
    'pointsLabel': pointsChip?.entry.label,
    'pointsChipTappable': pointsChip?.onTap != null,
    'poiListOpen': poiListPanel != null,
    'snackbarText': snackbarText,
    'transitControl': leftControls?.onTransitPressed != null,
    'transitPopup': leftControls?.isTransitPanelOpen == true,
    'transitLegendRendered': transitLegendRendered,
    'searchPinCount': searchPinCount,
    'detailName': detail?.result.name,
    'calloutName': calloutName,
    'categoryListLabel': categoryList?.activeCategory?.label,
    'leftFabStackingTested': leftFabStackingTested,
    'leftFabCoveredByPoiList': leftFabCoveredByPoiList,
    'leftFabTapHitsPoiList': leftFabTapHitsPoiList,
    'leftFabTapHitsLeftFab': leftFabTapHitsLeftFab,
    'mapDiagnostics': mapDiagnostics,
  });
}

void main() {
  final delegate = http.Client();
  http.runWithClient(() {
    enableFlutterDriverExtension(handler: _inspect);
    // This replaces only in-memory preferences; it does not reset stored app data.
    SharedPreferences.setMockInitialValues({
      'first_run': false,
      'showOnboardingScreen': false,
      'esri_map_runtime_controls': jsonEncode({'locationTrackingEnabled': false}),
    });
    // The driver's first command can arrive before asynchronous app startup
    // attaches its root widget. Keep a root attached while Firebase/Hive start.
    runApp(const SizedBox.shrink());
    app.main();
  }, () => _SmokeClient(delegate));
}
