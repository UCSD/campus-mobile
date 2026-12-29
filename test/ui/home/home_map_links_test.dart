import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/core/providers/bottom_nav.dart';
import 'package:campus_mobile_experimental/core/providers/cards.dart';
import 'package:campus_mobile_experimental/core/providers/connectivity.dart';
import 'package:campus_mobile_experimental/core/providers/notices.dart';
import 'package:campus_mobile_experimental/ui/home/home.dart';
import 'package:campus_mobile_experimental/ui/navigator/top.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  const links = MethodChannel('com.llfbandit.app_links/messages');
  const events = MethodChannel('com.llfbandit.app_links/events');
  String? initial;
  int cancellations = 0;

  setUp(() {
    initial = null;
    cancellations = 0;
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(links, (_) async => initial);
    messenger.setMockMethodCallHandler(events, (call) async {
      if (call.method == 'cancel') cancellations++;
      return null;
    });
  });

  Future<BottomNavigationBarProvider> show(WidgetTester tester) async {
    final navigation = BottomNavigationBarProvider();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: navigation),
          ChangeNotifierProvider(create: (_) => CustomAppBar()),
          ChangeNotifierProvider<CardsDataProvider>(create: (_) => _Cards()),
          ChangeNotifierProvider<NoticesDataProvider>(create: (_) => _Notices()),
          ChangeNotifierProvider(create: (_) => InternetConnectivityProvider()),
        ],
        child: MaterialApp(home: Scaffold(body: Home())),
      ),
    );
    await tester.pumpAndSettle();
    return navigation;
  }

  Future<void> link(WidgetTester tester, String uri) async {
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
      events.name,
      const StandardMethodCodec().encodeSuccessEnvelope(uri),
      (_) {},
    );
    await tester.pumpAndSettle();
  }

  testWidgets('cold-start query is decoded and delivered once', (tester) async {
    initial = 'campusmobile://deeplinking.searchmap?query=Geisel%20Library';
    final navigation = await show(tester);
    expect(navigation.currentIndex, NavigatorConstants.MAP_TAB);
    expect(navigation.takeMapSearch(ready: true), 'Geisel Library');
    await tester.pump();
    expect(navigation.takeMapSearch(ready: true), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('warm links work repeatedly and dispose cancels the listener', (tester) async {
    final navigation = await show(tester);
    for (final query in ['Geisel', 'Price Center']) {
      await link(
        tester,
        Uri(scheme: 'campusmobile', host: 'deeplinking.searchmap', queryParameters: {'query': query}).toString(),
      );
      expect(navigation.takeMapSearch(ready: true), query);
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(cancellations, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing, blank and unrelated queries are ignored safely', (tester) async {
    initial = 'campusmobile://deeplinking.searchmap';
    final navigation = await show(tester);
    await link(tester, 'campusmobile://deeplinking.searchmap?query=%20');
    await link(tester, 'campusmobile://other?query=Geisel');
    expect(navigation.currentIndex, NavigatorConstants.HOME_TAB);
    expect(navigation.takeMapSearch(ready: true), isNull);
    expect(tester.takeException(), isNull);
  });
}

class _Notices extends NoticesDataProvider {
  @override
  Future<void> loadFromCache() async {}
}

class _Cards extends CardsDataProvider {
  @override
  List<String> get cardOrder => [];
}
