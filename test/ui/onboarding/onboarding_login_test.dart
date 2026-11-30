import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/core/providers/user.dart';
import 'package:campus_mobile_experimental/ui/onboarding/onboarding_login.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel secureStorageChannel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  const String username = 'jod034@ucsd.edu';

  setUpAll(() async {
    final fonts = FontLoader('Brix Sans')
      ..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansRegular.otf'))
      ..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansBold.otf'));
    await fonts.load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    dotenv.testLoad(mergeWith: <String, String>{'USER_CREDENTIALS_PUBLIC_KEY': _testPublicKey});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      secureStorageChannel,
      (MethodCall call) async => null,
    );
  });

  Future<void> pumpLogin(WidgetTester tester, _StubUserDataProvider provider) async {
    // Realistic portrait phone viewport; bundled fonts are loaded in setUpAll
    // so text measures like it does on device.
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MultiProvider(
        providers: [ChangeNotifierProvider<UserDataProvider>.value(value: provider)],
        child: MaterialApp(
          routes: {RoutePaths.ONBOARDING_INITIAL: (_) => const Scaffold(body: SizedBox())},
          home: OnboardingLogin(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Finder rememberUsernameCheckbox() => find.byType(Checkbox).first;

  TextField emailField(WidgetTester tester) => tester.widget<TextField>(find.byType(TextField).first);

  group('Remember Username (onboarding login)', () {
    testWidgets('prefills the retained username on the next login', (tester) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('remember_username_enabled', true);
      await prefs.setString('remembered_username', username);

      await pumpLogin(tester, _StubUserDataProvider());

      expect(emailField(tester).controller!.text, username);
      expect(tester.widget<Checkbox>(rememberUsernameCheckbox()).value, isTrue);
    });

    testWidgets('leaves the email field empty when nothing was remembered', (tester) async {
      await pumpLogin(tester, _StubUserDataProvider());

      expect(emailField(tester).controller!.text, isEmpty);
      expect(tester.widget<Checkbox>(rememberUsernameCheckbox()).value, isFalse);
    });

    testWidgets('retains the username when enabled before signing in', (tester) async {
      final _StubUserDataProvider provider = _StubUserDataProvider();
      await pumpLogin(tester, provider);

      await tester.enterText(find.byType(TextField).first, username);
      await tester.tap(rememberUsernameCheckbox());
      await tester.pump();

      await tester.tap(find.text('SIGN IN'));
      await tester.pump();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('remember_username_enabled'), isTrue);
      expect(prefs.getString('remembered_username'), username);
    });

    testWidgets('clears the retained username when the checkbox is disabled', (tester) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('remember_username_enabled', true);
      await prefs.setString('remembered_username', username);

      await pumpLogin(tester, _StubUserDataProvider());

      await tester.tap(rememberUsernameCheckbox());
      await tester.pump();

      expect(await SharedPreferences.getInstance().then((p) => p.getString('remembered_username')), isNull);
      expect(await SharedPreferences.getInstance().then((p) => p.getBool('remember_username_enabled')), isFalse);
    });

    testWidgets('reopening the form after disabling shows no prefill', (tester) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('remember_username_enabled', true);
      await prefs.setString('remembered_username', username);

      await pumpLogin(tester, _StubUserDataProvider());
      await tester.tap(rememberUsernameCheckbox());
      await tester.pump();

      // Leaving the form disposes it; pump a different widget to tear the
      // login state down before reopening the login form.
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      await pumpLogin(tester, _StubUserDataProvider());

      expect(emailField(tester).controller!.text, isEmpty);
      expect(tester.widget<Checkbox>(rememberUsernameCheckbox()).value, isFalse);
      expect(await SharedPreferences.getInstance().then((p) => p.getString('remembered_username')), isNull);
    });

    testWidgets('label opt-out clears prefill after reopening without sign-in', (tester) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('remember_username_enabled', true);
      await prefs.setString('remembered_username', username);
      await pumpLogin(tester, _StubUserDataProvider());

      await tester.tap(find.text('Remember Username'));
      await tester.pumpAndSettle();
      expect(prefs.getString('remembered_username'), isNull);
      expect(prefs.getBool('remember_username_enabled'), isFalse);
      expect(emailField(tester).controller!.text, username);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await pumpLogin(tester, _StubUserDataProvider());
      expect(emailField(tester).controller!.text, isEmpty);
      expect(tester.widget<Checkbox>(rememberUsernameCheckbox()).value, isFalse);
    });

    testWidgets('keeps the typed username when toggling the checkbox off', (tester) async {
      await pumpLogin(tester, _StubUserDataProvider());

      await tester.enterText(find.byType(TextField).first, username);
      await tester.tap(rememberUsernameCheckbox());
      await tester.pump();

      expect(emailField(tester).controller!.text, username);
      expect(await SharedPreferences.getInstance().then((p) => p.getString('remembered_username')), isNull);
    });

    testWidgets('does not retain the username when signing in with the checkbox disabled', (tester) async {
      final _StubUserDataProvider provider = _StubUserDataProvider();
      await pumpLogin(tester, provider);

      await tester.enterText(find.byType(TextField).first, username);
      await tester.tap(find.text('SIGN IN'));
      await tester.pump();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('remember_username_enabled'), isFalse);
      expect(prefs.getString('remembered_username'), isNull);
    });

    testWidgets('passes the entered credentials to manual login unchanged', (tester) async {
      final _StubUserDataProvider provider = _StubUserDataProvider();
      await pumpLogin(tester, provider);

      await tester.enterText(find.byType(TextField).first, username);
      await tester.enterText(find.byType(TextField).last, 'secret-pass');
      await tester.tap(find.text('SIGN IN'));
      await tester.pump();

      expect(provider.manualLoginCalls, hasLength(1));
      expect(provider.manualLoginCalls.single.$1, username);
      expect(provider.manualLoginCalls.single.$2, 'secret-pass');
    });
  });
}

const String _testPublicKey = '''
-----BEGIN RSA PUBLIC KEY-----
MIIBCgKCAQEAqbrdayidT0ltVzlXml7ANxYvPdVd4/9AcTLMQ9ZTbw6AkjA+fT7C
PRDaE5pJ7KlPU85/eKVgqaHkLLwT4MWt9IIsUqNYDmZBa1ml6xlNGsCQyue0mRJU
bqVD2QvoVmfe5MrQ365VpOVCZ479kWJyPKRUOR2LY01Zndr3aHHk8uHRaI9t/Xtq
LxehtjzkIzhibNwNUEFr+NWp+wEAdKh0YDOoxOugg59C56/shHF0I54fC65CHbZx
97lPlJWbFErwY/ey6GZViasfkXEbSP8nEhDEg9QUw8xPIqPsqhsajWAkmc3ryXee
c4v1xzvlBodM2Kv/MPuxSw4FRHymhYgJLQIDAQAB
-----END RSA PUBLIC KEY-----
''';

class _StubUserDataProvider extends UserDataProvider {
  final List<(String, String)> manualLoginCalls = <(String, String)>[];

  @override
  Future manualLogin(String username, String password) async {
    manualLoginCalls.add((username, password));
    return true;
  }
}
