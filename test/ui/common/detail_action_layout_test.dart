import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/models/events.dart';
import 'package:campus_mobile_experimental/core/models/news.dart';
import 'package:campus_mobile_experimental/core/providers/events.dart';
import 'package:campus_mobile_experimental/ui/events/events_detail_view.dart';
import 'package:campus_mobile_experimental/ui/news/news_detail_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  setUpAll(() async {
    await (FontLoader('Brix Sans')..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansRegular.otf'))).load();
  });

  for (final width in [320.0, 360.0]) {
    for (final event in [false, true]) {
      testWidgets('${event ? 'event' : 'news'} detail action uses available width at $width', (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: campusMobileLightTheme,
            home: event
                ? ChangeNotifierProvider(
                    create: (_) => EventsDataProvider(),
                    child: EventDetailView(
                      data: EventModel(
                        title: 'Campus event',
                        startDate: DateTime(2026, 12, 29, 10),
                        endDate: DateTime(2026, 12, 29, 11),
                        imageHQ: '',
                        imageThumb: '',
                        link: 'https://ucsd.edu',
                      ),
                    ),
                  )
                : NewsDetailView(
                    data: Item(
                      date: DateTime(2026, 12, 29),
                      title: 'Campus news',
                      description: 'Details',
                      link: 'https://ucsd.edu',
                      image: '',
                    ),
                  ),
          ),
        );
        await tester.pumpAndSettle();
        final button = find.byType(ElevatedButton);
        expect(tester.getSize(button).width, width - 32);
        expect(find.descendant(of: button, matching: find.byType(FittedBox)), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final event in [false, true]) {
    testWidgets('${event ? 'event' : 'news'} action wraps rather than shrinks enlarged text', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: campusMobileLightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: event
                  ? const GoToEventPageButton(link: 'https://ucsd.edu')
                  : const ContinueReadingButton(link: 'https://ucsd.edu'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final button = find.byType(ElevatedButton);
      final label = find.text(event ? 'GO TO EVENT PAGE' : 'FULL STORY');
      expect(find.descendant(of: button, matching: find.byType(FittedBox)), findsNothing);
      expect(tester.getRect(button).contains(tester.getRect(label).center), isTrue);
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    });
  }
}
