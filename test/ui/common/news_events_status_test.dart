import 'package:campus_mobile_experimental/core/models/events.dart';
import 'package:campus_mobile_experimental/core/models/news.dart';
import 'package:campus_mobile_experimental/core/providers/cards.dart';
import 'package:campus_mobile_experimental/core/providers/events.dart';
import 'package:campus_mobile_experimental/core/providers/news.dart';
import 'package:campus_mobile_experimental/ui/common/card_container.dart';
import 'package:campus_mobile_experimental/ui/events/events_card_list.dart';
import 'package:campus_mobile_experimental/ui/news/news_card.dart';
import 'package:campus_mobile_experimental/ui/news/news_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

Item story() =>
    Item(date: DateTime(2026, 12, 29), title: 'Recovered story', description: 'Details', image: '', link: '');
EventModel event() => EventModel(
  title: 'Recovered event',
  startDate: DateTime(2026, 12, 29, 10),
  endDate: DateTime(2026, 12, 29, 11),
  imageHQ: '',
  imageThumb: '',
);

void main() {
  for (final title in ['NEWS', 'EVENTS']) {
    testWidgets('$title card distinguishes failed retrieval from an empty result', (tester) async {
      var retries = 0;
      Widget card(String error) => MaterialApp(
        home: Scaffold(
          body: CardContainer(
            titleText: title,
            isLoading: false,
            reload: () => retries++,
            hide: () {},
            active: true,
            hideMenu: true,
            errorText: error,
            child: () => const SizedBox(),
          ),
        ),
      );
      await tester.pumpWidget(card('Connection timed out'));
      expect(find.text('Unable to load ${title.toLowerCase()}. Please try again.'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      expect(retries, 1);
      await tester.pumpWidget(card(title == 'NEWS' ? 'No articles found.' : 'No events found.'));
      expect(find.text('Retry'), findsNothing);
      expect(find.text(title == 'NEWS' ? 'No articles found.' : 'No events found.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('full news view keeps its app bar through loading, empty and failure states', (tester) async {
    final news = _News();
    await tester.pumpWidget(
      ChangeNotifierProvider<NewsDataProvider>.value(
        value: news,
        child: const MaterialApp(home: NewsList()),
      ),
    );
    expect(find.text('No articles found.'), findsOneWidget);
    expect(find.byType(AppBar), findsOneWidget);
    news.loading = true;
    news.notifyListeners();
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(AppBar), findsOneWidget);
    news.loading = false;
    news.failure = 'Timeout';
    news.notifyListeners();
    await tester.pump();
    expect(find.text('No articles found.'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(news.retries, 1);
    expect(find.textContaining('Recovered story', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('full events view distinguishes failure and recovers through Retry', (tester) async {
    final events = _Events();
    await tester.pumpWidget(
      ChangeNotifierProvider<EventsDataProvider>.value(
        value: events,
        child: const MaterialApp(home: EventsCardList()),
      ),
    );
    expect(find.text('No events found.'), findsOneWidget);
    events.loading = true;
    events.notifyListeners();
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(AppBar), findsOneWidget);
    events.loading = false;
    events.failure = 'Timeout';
    events.notifyListeners();
    await tester.pump();
    expect(find.text('No events found.'), findsNothing);
    expect(find.text('Unable to load events. Please try again.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(events.retries, 1);
    expect(find.text('Recovered event'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('news card retains a short existing list during refresh and failure', (tester) async {
    final news = _News()..items = [story()];
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<NewsDataProvider>.value(value: news),
          ChangeNotifierProvider<CardsDataProvider>(create: (_) => _Cards()),
        ],
        child: MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: NewsCard())),
        ),
      ),
    );
    await tester.pumpAndSettle();
    news.loading = true;
    news.notifyListeners();
    await tester.pump();
    expect(find.textContaining('Recovered story', findRichText: true), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    news.loading = false;
    news.failure = 'Timeout';
    news.notifyListeners();
    await tester.pump();
    expect(find.textContaining('Recovered story', findRichText: true), findsOneWidget);
    expect(find.text('Unable to refresh. Showing last available news.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _Cards extends CardsDataProvider {
  @override
  Map<String, bool> get cardStates => {'news': true};
}

class _News extends NewsDataProvider {
  bool loading = false;
  String? failure;
  int retries = 0;
  List<Item> items = [];
  @override
  bool get isLoading => loading;
  @override
  String? get error => failure;
  @override
  NewsModel get newsModels => NewsModel(items: items);
  @override
  void fetchNews() {
    retries++;
    failure = null;
    items = [story()];
    notifyListeners();
  }
}

class _Events extends EventsDataProvider {
  bool loading = false;
  String? failure;
  int retries = 0;
  List<EventModel> items = [];
  @override
  bool get isLoading => loading;
  @override
  bool get hasData => items.isNotEmpty;
  @override
  String? get error => failure;
  @override
  List<EventModel> get eventsModels => items;
  @override
  Future<void> fetchEvents() async {
    retries++;
    failure = null;
    items = [event()];
    notifyListeners();
  }
}
