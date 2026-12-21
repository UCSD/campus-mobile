import 'dart:convert';
import 'package:arcgis_maps/arcgis_maps.dart';
import 'package:campus_mobile_experimental/core/services/esri_map_services/esrimap_config_service.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_fallback.dart';
import 'package:campus_mobile_experimental/main.dart' as app;
import 'package:flutter/widgets.dart';
import 'package:flutter_driver/driver_extension.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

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
  void visit(Element element) {
    if (element.widget is ArcGISMapView) {
      view = element.widget as ArcGISMapView;
      mapCount++;
    }
    if (element.widget is EsriMapFallback) fallback = true;
    element.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
  var ready = false;
  double? scale;
  if (view != null) {
    final controller = view!.controllerProvider();
    final map = controller.arcGISMap;
    if (map != null && map.loadStatus == LoadStatus.loaded) {
      ready =
          controller.geoModelError == null &&
          controller.drawStatus == DrawStatus.completed &&
          map.basemap!.baseLayers.every(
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
  return jsonEncode({'maps': mapCount, 'ready': ready, 'fallback': fallback, 'scale': scale});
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
    app.main();
  }, () => _SmokeClient(delegate));
}
