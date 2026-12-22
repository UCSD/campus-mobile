import 'package:flutter/foundation.dart';

/// Updates only the chrome that displays changed camera values.
class EsriMapViewpointDisplay {
  final rotation = ValueNotifier<double>(0);
  final scale = ValueNotifier<double>(24000);
  final center = ValueNotifier<(double, double)?>(null);
  final locationRevision = ValueNotifier<int>(0);
  late final changes = Listenable.merge([rotation, scale, center, locationRevision]);

  void notifyLocationChanged() => locationRevision.value++;

  void update({double? rotation, double? scale, (double, double)? center}) {
    if (rotation != null && rotation.isFinite) this.rotation.value = (rotation * 10).round() / 10;
    if (scale != null && scale.isFinite && scale > 0) this.scale.value = (scale * 10).round() / 10;
    if (center != null && center.$1.isFinite && center.$2.isFinite) this.center.value = center;
  }

  void dispose() {
    rotation.dispose();
    scale.dispose();
    center.dispose();
    locationRevision.dispose();
  }
}
