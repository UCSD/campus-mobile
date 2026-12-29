import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/models/events.dart';
import 'package:campus_mobile_experimental/core/providers/events.dart';
import 'package:campus_mobile_experimental/ui/events/events_detail_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  setUpAll(() async {
    await (FontLoader('Brix Sans')..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansRegular.otf'))).load();
  });

  for (final brightness in Brightness.values) {
    for (final scale in [1.0, 2.0]) {
      for (final width in [320.0, 390.0]) {
        testWidgets('event location and time fit $width at ${scale}x in ${brightness.name}', (tester) async {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            ChangeNotifierProvider(
              create: (_) => EventsDataProvider(),
              child: MaterialApp(
                theme: brightness == Brightness.dark ? campusMobileDarkTheme : campusMobileLightTheme,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: EventDetailView(
                  data: EventModel(
                    title: 'Campus event',
                    startDate: DateTime(2026, 12, 29, 10),
                    endDate: DateTime(2026, 12, 29, 11),
                    imageHQ: '',
                    imageThumb: '',
                    location: 'Price Center Ballroom East',
                    link: 'https://ucsd.edu',
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final time = find.byWidgetPredicate(
            (widget) => widget is Text && (widget.semanticsLabel?.startsWith('From: ') ?? false),
          );
          expect(time, findsOneWidget);
          expect(tester.widget<Text>(time).data, contains('10:00'));
          expect(tester.widget<Text>(time).data, contains('11:00'));
          final bounds = tester.getRect(time);
          expect(bounds.left, greaterThanOrEqualTo(0));
          expect(bounds.right, lessThanOrEqualTo(width));
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
