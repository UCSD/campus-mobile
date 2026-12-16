import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/providers/cards.dart';
import 'package:campus_mobile_experimental/core/providers/speed_test.dart';
import 'package:campus_mobile_experimental/ui/common/card_container.dart';
import 'package:campus_mobile_experimental/ui/wifi/wifi_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final bodyFonts = FontLoader('Brix Sans')
      ..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansMedium.otf'))
      ..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansMedium-Italic.otf'))
      ..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansBold.otf'));
    final headingFonts = FontLoader('Refrigerator Deluxe')
      ..addFont(rootBundle.load('assets/fonts/Refrigerator Deluxe Bold.otf'));
    await bodyFonts.load();
    await headingFonts.load();
  });

  testWidgets('initial state renders guidance and actions, and report issue explains the prerequisite', (tester) async {
    final provider = await _showCard(tester);

    expect(find.text(CardTitleConstants.TITLE_MAP[WiFiCard.cardId]!), findsOneWidget);
    expect(find.text('Help identify campus WiFi issues.'), findsOneWidget);
    expect(find.text('TEST SPEED'), findsOneWidget);
    expect(find.text('REPORT ISSUE'), findsOneWidget);

    await tester.tap(find.text('REPORT ISSUE'));
    await tester.pumpAndSettle();

    expect(find.text(WifiConstants.WIFI_ISSUE_FAILED_TITLE), findsOneWidget);
    expect(find.text(WifiConstants.WIFI_ISSUE_FAILED_DESC), findsOneWidget);
    expect(provider.reportCalls, 0);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    await tester.tap(find.text('TEST SPEED'));
    await tester.pump();
    expect(provider.startCalls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('loading state shows the card spinner instead of content', (tester) async {
    await _showCard(tester, state: const SpeedTestInitializing(), loading: true);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Help identify campus WiFi issues.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('running state renders phase labels and clamped progress', (tester) async {
    final provider = await _showCard(
      tester,
      state: const SpeedTestRunning(
        phase: SpeedTestPhase.download,
        downloadProgress: 0.25,
        uploadProgress: 0,
        currentSpeedMbps: 0,
        secondsElapsed: 0,
      ),
    );

    expect(find.text('Testing download...'), findsOneWidget);
    expect(find.text('12.5 %'), findsOneWidget);

    provider.setTestState(
      const SpeedTestRunning(
        phase: SpeedTestPhase.upload,
        downloadProgress: 1,
        uploadProgress: 0.8,
        currentSpeedMbps: 10,
        secondsElapsed: 5,
      ),
    );
    await tester.pump();

    expect(find.text('Testing upload...'), findsOneWidget);
    expect(find.text('90.0 %'), findsOneWidget);

    provider.setTestState(
      const SpeedTestRunning(
        phase: SpeedTestPhase.download,
        downloadProgress: double.nan,
        uploadProgress: double.infinity,
        currentSpeedMbps: double.nan,
        secondsElapsed: 0,
      ),
    );
    await tester.pump();
    expect(find.text('0.0 %'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('success state shows distinct download and upload speeds', (tester) async {
    await _showCard(tester, state: const SpeedTestSuccess(downloadMbps: 42.1, uploadMbps: 8.5));

    expect(find.text('Download speed:'), findsOneWidget);
    expect(find.text('Upload speed:'), findsOneWidget);
    expect(find.text('42.1 Mbps'), findsOneWidget);
    expect(find.text('8.50 Mbps'), findsOneWidget);

    final downloadRow = find.ancestor(of: find.text('Download speed:'), matching: find.byType(Row)).first;
    final uploadRow = find.ancestor(of: find.text('Upload speed:'), matching: find.byType(Row)).first;
    expect(find.descendant(of: downloadRow, matching: find.text('42.1 Mbps')), findsOneWidget);
    expect(find.descendant(of: downloadRow, matching: find.text('8.50 Mbps')), findsNothing);
    expect(find.descendant(of: uploadRow, matching: find.text('8.50 Mbps')), findsOneWidget);
    expect(find.descendant(of: uploadRow, matching: find.text('42.1 Mbps')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('finished state starts another test and reports according to the result', (tester) async {
    final provider = await _showCard(tester, state: const SpeedTestSuccess(downloadMbps: 20, uploadMbps: 5));

    await tester.tap(find.text('TEST SPEED'));
    await tester.pump();
    expect(provider.startCalls, 1);

    await tester.tap(find.text('REPORT ISSUE'));
    await tester.pumpAndSettle();
    expect(provider.reportCalls, 1);
    expect(find.text(WifiConstants.WIFI_ISSUE_SUCCESS_TITLE), findsOneWidget);
    expect(find.text(WifiConstants.WIFI_ISSUE_SUCCESS_DESC), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    provider.reportResult = false;
    await tester.tap(find.text('REPORT ISSUE'));
    await tester.pumpAndSettle();
    expect(provider.reportCalls, 2);
    expect(find.text(WifiConstants.WIFI_ISSUE_FAILED_TITLE), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('timeout state distinguishes completed download and timed out upload', (tester) async {
    final provider = await _showCard(
      tester,
      state: const SpeedTestTimeout(downloadMbps: 0, uploadMbps: 0, downloadCompleted: false),
    );

    expect(find.text('N/A (Timed Out)'), findsNWidgets(2));

    provider.setTestState(const SpeedTestTimeout(downloadMbps: 12.3, uploadMbps: 0, downloadCompleted: true));
    await tester.pump();

    expect(find.text('12.3 Mbps'), findsOneWidget);
    expect(find.text('N/A (Timed Out)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unavailable, simulated, and failure states render and retry', (tester) async {
    final provider = await _showCard(tester, state: const SpeedTestUnavailable());

    expect(find.text('Connect to a UCSD Network'), findsOneWidget);
    await tester.tap(find.text('TRY AGAIN'));
    await tester.pump();
    expect(provider.initCalls, 1);

    provider.setTestState(const SpeedTestSimulated());
    await tester.pump();
    expect(find.text('Sorry'), findsOneWidget);
    expect(find.text('This feature is only available on physical devices.'), findsOneWidget);

    provider.setTestState(const SpeedTestFailure('network failed'));
    await tester.pump();
    expect(find.text('Unable to complete the speed test.'), findsOneWidget);
    expect(find.text('Check your connection and try again.'), findsOneWidget);
    await tester.tap(find.text('TRY AGAIN'));
    await tester.pump();
    expect(provider.initCalls, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rebuilds do not add listeners or send diagnostics from build', (tester) async {
    final provider = await _showCard(tester, state: const SpeedTestSuccess(downloadMbps: 20, uploadMbps: 5));
    final initialListenerAdds = provider.addedListeners;

    for (var i = 0; i < 4; i++) {
      provider.emit();
      await tester.pump();
    }

    expect(provider.addedListeners, initialListenerAdds);
    expect(provider.diagnosticCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('card reload callback delegates to the provider', (tester) async {
    final provider = await _showCard(tester);
    final card = tester.widget<CardContainer>(find.byType(CardContainer));

    card.reload();
    await tester.pump();

    expect(provider.initCalls, 1);
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('all states fit a 320px screen in ${brightness.name} mode at ${scale}x text', (tester) async {
        final provider = await _showCard(tester, size: const Size(320, 640), brightness: brightness, textScale: scale);

        final states = <SpeedTestState>[
          const SpeedTestIdle(),
          const SpeedTestRunning(
            phase: SpeedTestPhase.download,
            downloadProgress: 0.25,
            uploadProgress: 0,
            currentSpeedMbps: 12.3,
            secondsElapsed: 2,
          ),
          const SpeedTestSuccess(downloadMbps: 123.4, uploadMbps: 56.78),
          const SpeedTestTimeout(downloadMbps: 12.3, uploadMbps: 0, downloadCompleted: true),
          const SpeedTestUnavailable(),
          const SpeedTestSimulated(),
          const SpeedTestFailure('network failed'),
        ];

        for (final state in states) {
          provider.setTestState(state);
          await tester.pump();

          expect(tester.takeException(), isNull, reason: state.runtimeType.toString());
          expect(find.text('TEST WIFI SPEED'), findsOneWidget);
          final cardRect = tester.getRect(find.byType(CardContainer));
          expect(cardRect.right, lessThanOrEqualTo(320));
        }
      });
    }
  }
}

Future<_FakeSpeedTestProvider> _showCard(
  WidgetTester tester, {
  SpeedTestState state = const SpeedTestIdle(),
  bool loading = false,
  bool reportResult = true,
  Size size = const Size(400, 900),
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final provider = _FakeSpeedTestProvider(state: state, loading: loading, reportResult: reportResult);
  final cards = CardsDataProvider();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    provider.dispose();
    cards.dispose();
  });

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SpeedTestProvider>.value(value: provider),
        ChangeNotifierProvider<CardsDataProvider>.value(value: cards),
      ],
      child: MaterialApp(
        theme: _theme(brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: WiFiCard()),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return provider;
}

ThemeData _theme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  return ThemeData(
    useMaterial3: false,
    brightness: brightness,
    fontFamily: 'Brix Sans',
    textTheme: TextTheme(
      titleLarge: isDark ? cardTitleStyleDark : cardTitleStyleLight,
      titleMedium: isDark ? titleMediumDark : titleMediumLight,
      titleSmall: isDark ? titleSmallDark : titleSmallLight,
      bodyMedium: isDark ? bodyMediumDark : bodyMediumLight,
      labelLarge: isDark ? labelLargeStyleDark : labelLargeStyleLight,
    ),
    colorScheme: ColorScheme.fromSwatch(primarySwatch: ColorPrimary).copyWith(
      brightness: brightness,
      surface: isDark ? darkButtonColor : lightButtonColor,
      secondary: isDark ? lightAccentColor : darkAccentColor,
    ),
  );
}

class _FakeSpeedTestProvider extends SpeedTestProvider {
  _FakeSpeedTestProvider({required SpeedTestState state, required bool loading, required this.reportResult})
    : _testState = state,
      _testLoading = loading;

  SpeedTestState _testState;
  bool _testLoading;
  bool reportResult;

  int initCalls = 0;
  int startCalls = 0;
  int reportCalls = 0;
  int diagnosticCalls = 0;
  int addedListeners = 0;

  @override
  SpeedTestState get state => _testState;

  @override
  bool get isLoading => _testLoading;

  @override
  String? get error => null;

  @override
  Future<void> init() async {
    initCalls++;
    emit();
  }

  @override
  Future<void> startSpeedTest() async {
    startCalls++;
    emit();
  }

  @override
  Future<bool> reportIssue() async {
    reportCalls++;
    return reportResult;
  }

  @override
  Future<bool> sendNetworkDiagnostics([num? lastSpeed]) async {
    diagnosticCalls++;
    return true;
  }

  @override
  void addListener(VoidCallback listener) {
    addedListeners++;
    super.addListener(listener);
  }

  void setTestState(SpeedTestState state, {bool? loading}) {
    _testState = state;
    if (loading != null) _testLoading = loading;
    emit();
  }

  void emit() => notifyListeners();
}
