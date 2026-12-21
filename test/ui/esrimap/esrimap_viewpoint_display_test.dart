import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_viewpoint_display.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('camera updates rebuild relevant chrome without rebuilding the surrounding screen', (tester) async {
    final display = EsriMapViewpointDisplay();
    var screenBuilds = 0;
    var compassBuilds = 0;
    var scaleBuilds = 0;
    await tester.pumpWidget(
      Builder(
        builder: (_) {
          screenBuilds++;
          return Column(
            children: [
              ValueListenableBuilder<double>(
                valueListenable: display.rotation,
                builder: (_, rotation, _) {
                  compassBuilds++;
                  return const SizedBox();
                },
              ),
              ValueListenableBuilder<double>(
                valueListenable: display.scale,
                builder: (_, scale, _) {
                  scaleBuilds++;
                  return const SizedBox();
                },
              ),
            ],
          );
        },
      ),
    );
    display.update(rotation: 90, center: (1, 2));
    await tester.pump();
    expect(screenBuilds, 1);
    expect(compassBuilds, 2);
    expect(scaleBuilds, 1);
    display.update(rotation: 90.01, scale: 24000.01);
    await tester.pump();
    expect(compassBuilds, 2);
    expect(scaleBuilds, 1);
    display.update(scale: 12000);
    await tester.pump();
    expect(scaleBuilds, 2);
    expect(screenBuilds, 1);
    display.update(rotation: double.nan, scale: double.infinity, center: (double.nan, 2));
    expect(display.rotation.value, 90);
    expect(display.scale.value, 12000);
    expect(display.center.value, (1.0, 2.0));
    await tester.pumpWidget(const SizedBox());
    display.dispose();
  });
}
