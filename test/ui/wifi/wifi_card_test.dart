import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/providers/cards.dart';
import 'package:campus_mobile_experimental/core/providers/speed_test.dart';
import 'package:campus_mobile_experimental/ui/wifi/wifi_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  setUpAll(() async {
    await (FontLoader('Brix Sans')..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansRegular.otf'))).load();
  });
  setUp(() => dotenv.testLoad(fileInput: 'MOBILE_APP_LOGGER=https://example.invalid'));

  for (final brightness in Brightness.values) {
    testWidgets('Wi-Fi result keeps upload and download speeds distinct in ${brightness.name}', (tester) async {
      tester.view.physicalSize = const Size(640, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final speed = _Speed()..isUCSDWiFi = true;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<CardsDataProvider>(create: (_) => _Cards()),
            ChangeNotifierProvider<SpeedTestProvider>.value(value: speed),
          ],
          child: MaterialApp(
            theme: brightness == Brightness.dark ? campusMobileDarkTheme : campusMobileLightTheme,
            home: Scaffold(body: SingleChildScrollView(child: WiFiCard())),
          ),
        ),
      );
      await tester.pumpAndSettle();
      speed.complete();
      await tester.pumpAndSettle();
      final download = find.ancestor(of: find.text('Download speed:'), matching: find.byType(Row));
      final upload = find.ancestor(of: find.text('Upload speed:'), matching: find.byType(Row));
      expect(find.descendant(of: download, matching: find.text('100 Mbps')), findsOneWidget);
      expect(find.descendant(of: upload, matching: find.text('12.5 Mbps')), findsOneWidget);
      expect(find.descendant(of: upload, matching: find.text('100 Mbps')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      speed.dispose();
    });
  }
}

class _Cards extends CardsDataProvider {
  @override
  Map<String, bool> get cardStates => {'speed_test': true};
}

class _Speed extends SpeedTestProvider {
  bool done = false;
  void complete() {
    done = true;
    notifyListeners();
  }

  @override
  Future<void> init() async {}
  @override
  bool get onSimulator => false;
  @override
  bool get speedTestDone => done;
  @override
  double get speed => 100;
  @override
  double get uploadSpeed => 12.5;
  @override
  Future<bool> sendNetworkDiagnostics(int? lastSpeed) async => true;
}
