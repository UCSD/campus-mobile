import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_fallback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('fallback shows only the failure message and yellow explicit retry on a small screen', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var retries = 0;
    for (final theme in [campusMobileLightTheme, campusMobileDarkTheme]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: EsriMapFallback(onRetry: () => retries++, isRetryPending: false),
        ),
      );
      expect(find.text('The Campus Map could not load.\nPlease try again.'), findsOneWidget);
      expect(find.byType(Text), findsNWidgets(2));
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(ListView), findsNothing);
      final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
      expect(button.style!.backgroundColor!.resolve({}), actionButtonBackgroundColor);
      expect(button.style!.foregroundColor!.resolve({}), lightPrimaryColor);
      final previousRetries = retries;
      await tester.tap(find.text('Reload map'));
      await tester.pump(const Duration(seconds: 30));
      expect(retries, previousRetries + 1, reason: 'Recovery must be user triggered.');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('retry is disabled while pending and becomes usable when ready', (tester) async {
    var retries = 0;
    Widget app(bool pending) => MaterialApp(
      home: EsriMapFallback(onRetry: () => retries++, isRetryPending: pending),
    );
    await tester.pumpWidget(app(true));
    expect(tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed, isNull);
    await tester.tap(find.text('Reload map'));
    expect(retries, 0);
    await tester.pumpWidget(app(false));
    await tester.tap(find.text('Reload map'));
    expect(retries, 1);
    expect(tester.takeException(), isNull);
  });
}
