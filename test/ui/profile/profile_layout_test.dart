import 'dart:io';
import 'dart:ui' as ui;

import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/models/user_profile.dart';
import 'package:campus_mobile_experimental/core/providers/user.dart';
import 'package:campus_mobile_experimental/core/services/remembered_username.dart';
import 'package:campus_mobile_experimental/ui/profile/profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    await (FontLoader('Brix Sans')
          ..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansRegular.otf'))
          ..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansMedium.otf'))
          ..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansBold.otf')))
        .load();
    await (FontLoader(
      'Refrigerator Deluxe',
    )..addFont(rootBundle.load('assets/fonts/Refrigerator Deluxe Bold.otf'))).load();
    await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'BUILD_ENV=PROD');
    PackageInfo.setMockInitialValues(
      appName: 'UC San Diego',
      packageName: 'edu.ucsd.mobile',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  for (final brightness in Brightness.values) {
    for (final (size, scale, keyboard) in [
      (const Size(448, 992), 1.0, false),
      (const Size(320, 640), 1.0, false),
      (const Size(320, 640), 2.0, false),
      (const Size(360, 640), 1.5, true),
    ]) {
      testWidgets('${brightness.name} profile fits ${size.width} wide, text $scale, keyboard $keyboard', (
        tester,
      ) async {
        await _pumpProfile(tester, _User(), brightness, size: size, scale: scale, keyboard: keyboard);

        final heading = tester.getRect(find.text('Single Sign-On'));
        final fields = find.byType(TextField);
        final email = tester.getRect(fields.first);
        final password = tester.getRect(fields.last);
        final button = tester.getRect(find.byType(ElevatedButton));
        expect(heading.left, 16);
        for (final rect in [email, password, button]) {
          expect(rect.left, heading.left);
          expect(rect.right, size.width - 16);
        }
        expect(email.bottom, lessThan(password.top));
        expect(password.bottom, lessThan(button.top));
        final recoveryButton = find.widgetWithText(TextButton, 'Forgot password?');
        final recovery = tester.getRect(recoveryButton);
        expect(recovery.center.dx, closeTo(size.width / 2, 0.1));
        expect(recovery.height, greaterThanOrEqualTo(44));
        expect(find.text('Use your UC San Diego account.'), findsNothing);
        expect(tester.takeException(), isNull);

        if (size.width == 448) await _capturePreview(tester, brightness);
        await tester.ensureVisible(recoveryButton);
        await tester.pumpAndSettle();
        final divider = tester.getRect(find.byType(Divider).first);
        expect(divider.top - tester.getRect(recoveryButton).bottom, inInclusiveRange(8, 9));
        await tester.scrollUntilVisible(
          find.text('SETTINGS & SUPPORT'),
          100,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.getRect(find.text('SETTINGS & SUPPORT')).left, heading.left);
        await tester.scrollUntilVisible(find.text('Triton Credits'), 100, scrollable: find.byType(Scrollable).first);
        await tester.pumpAndSettle();
        expect(find.text('Triton Credits').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('${brightness.name} login keeps entered text readable and controls usable', (tester) async {
      final user = _User();
      await _pumpProfile(tester, user, brightness);
      final fields = find.byType(TextField);
      await tester.enterText(fields.first, 'student@ucsd.edu');
      await tester.enterText(fields.last, 'test-password');
      final field = tester.widget<TextField>(fields.first);
      final background = brightness == Brightness.dark ? darkPrimaryColor : lightAccentColor;
      expect(_contrast(field.style!.color!, background), greaterThanOrEqualTo(4.5));
      expect(_contrast(field.decoration!.hintStyle!.color!, background), greaterThanOrEqualTo(4.5));
      expect(_contrast(lightPrimaryColor, actionButtonBackgroundColor), greaterThanOrEqualTo(4.5));
      expect(tester.widget<TextField>(fields.last).obscureText, isTrue);
      await tester.tap(find.byTooltip('Show password'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(fields.last).obscureText, isFalse);
      await tester.tap(find.text('Remember username'));
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(user.credentials, ('student@ucsd.edu', 'test-password'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('${brightness.name} settings navigation still opens card settings', (tester) async {
      await _pumpProfile(tester, _User(), brightness);
      await tester.ensureVisible(find.text('Card Settings'));
      await tester.tap(find.text('Card Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Card settings destination'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final (size, scale) in [(const Size(448, 992), 1.0), (const Size(320, 640), 2.0)]) {
      testWidgets('${brightness.name} signed-in profile fits ${size.width} wide with text $scale', (tester) async {
        await _pumpProfile(tester, _User(loggedIn: true), brightness, size: size, scale: scale);
        final username = find.text('student@ucsd.edu');
        final style = tester.widget<Text>(username).style!;
        expect(
          _contrast(style.color!, brightness == Brightness.dark ? darkPrimaryColor : lightAccentColor),
          greaterThanOrEqualTo(4.5),
        );
        expect(find.text('Logged in as'), findsOneWidget);
        final logout = find.widgetWithText(ElevatedButton, 'Log out');
        expect(logout.hitTestable(), findsOneWidget);
        expect(tester.getRect(username).right, lessThan(tester.getRect(logout).left));
        expect(tester.getRect(logout).right, size.width - 16);
        expect(tester.getRect(logout).height, greaterThanOrEqualTo(44));
        if (size.width == 448) await _capturePreview(tester, brightness, prefix: 'signed-in-');
        await tester.ensureVisible(find.text('Report a Campus Facility Issue'));
        await tester.pumpAndSettle();
        expect(find.text('Report a Campus Facility Issue').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('${brightness.name} logout returns to the form and preserves the remembered email', (tester) async {
      SharedPreferences.setMockInitialValues({RememberedUsername.preferenceKey: 'student@ucsd.edu'});
      final user = _User(loggedIn: true);
      await _pumpProfile(tester, user, brightness);
      await tester.tap(find.text('Log out'));
      await tester.pumpAndSettle();
      expect(user.loggedIn, isFalse);
      expect(find.text('Single Sign-On'), findsOneWidget);
      expect(find.text('Logged in as'), findsNothing);
      expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, 'student@ucsd.edu');
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
      expect(find.text('Report a Campus Facility Issue'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}

Future<void> _pumpProfile(
  WidgetTester tester,
  _User user,
  Brightness brightness, {
  Size size = const Size(448, 992),
  double scale = 1,
  bool keyboard = false,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.viewInsets = FakeViewPadding(bottom: keyboard ? 840 : 0);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider<UserDataProvider>.value(
      value: user,
      child: MaterialApp(
        theme: campusMobileLightTheme,
        darkTheme: campusMobileDarkTheme,
        themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        routes: {RoutePaths.CARDS_VIEW: (_) => const Scaffold(body: Text('Card settings destination'))},
        home: RepaintBoundary(
          key: const ValueKey('profile-preview'),
          child: Scaffold(
            appBar: AppBar(title: const Text('PROFILE', style: appBarTitleStyle), centerTitle: true, toolbarHeight: 50),
            body: _ProfileWithoutDeepLinks(),
            bottomNavigationBar: BottomNavigationBar(
              type: BottomNavigationBarType.fixed,
              currentIndex: 4,
              showSelectedLabels: false,
              showUnselectedLabels: false,
              items: const [
                BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
                BottomNavigationBarItem(icon: Icon(Icons.map), label: 'Map'),
                BottomNavigationBarItem(icon: Icon(Icons.assistant), label: 'Assistant'),
                BottomNavigationBarItem(icon: Icon(Icons.notifications), label: 'Notifications'),
                BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Profile'),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

// Isolate layout from native deep-link events; use the production build method.
class _ProfileWithoutDeepLinks extends Profile {
  @override
  Future<Null> initUniLinks(BuildContext context) async => null;
}

class _User extends UserDataProvider {
  _User({this.loggedIn = false});
  bool loggedIn;
  (String, String)? credentials;
  @override
  bool get isLoading => false;
  @override
  bool get isLoggedIn => loggedIn;
  @override
  UserProfileModel get userProfileModel => UserProfileModel(username: 'student@ucsd.edu');
  @override
  Future<bool> manualLogin(String username, String password) async {
    credentials = (username, password);
    return true;
  }

  @override
  Future<void> logout({bool clearChatHistory = false}) async {
    loggedIn = false;
    notifyListeners();
  }
}

double _contrast(Color foreground, Color background) {
  final first = foreground.computeLuminance();
  final second = background.computeLuminance();
  return first > second ? (first + 0.05) / (second + 0.05) : (second + 0.05) / (first + 0.05);
}

Future<void> _capturePreview(WidgetTester tester, Brightness brightness, {String prefix = ''}) async {
  final directory = Platform.environment['PROFILE_PREVIEW_DIR'];
  if (directory == null) return;
  await tester.runAsync(() async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('profile-preview')));
    final preview = await boundary.toImage(pixelRatio: 2);
    final bytes = await preview.toByteData(format: ui.ImageByteFormat.png);
    await Directory(directory).create(recursive: true);
    await File('$directory/$prefix${brightness.name}.png').writeAsBytes(bytes!.buffer.asUint8List());
    preview.dispose();
  });
}
