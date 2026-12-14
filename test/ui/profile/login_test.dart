import 'dart:async';

import 'package:campus_mobile_experimental/core/providers/user.dart';
import 'package:campus_mobile_experimental/core/services/remembered_username.dart';
import 'package:campus_mobile_experimental/ui/profile/login.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

const String _remembered = 'cjgibson@ucsd.edu';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('a remembered email is prefilled and the box starts checked', (tester) async {
    SharedPreferences.setMockInitialValues({RememberedUsername.preferenceKey: _remembered});
    final user = _FakeUserDataProvider();

    await _pumpLogin(tester, user);

    expect(find.text(_remembered), findsOneWidget);
    expect(_checkbox(tester).value, isTrue);
    expect(find.text('Remember username'), findsOneWidget);
  });

  testWidgets('nothing remembered leaves the email blank and the box unchecked', (tester) async {
    final user = _FakeUserDataProvider();

    await _pumpLogin(tester, user);

    expect(tester.widget<TextField>(find.byType(TextField).first).decoration!.labelText, 'UCSD Email');
    expect(_checkbox(tester).value, isFalse);
    expect((tester.widget<TextField>(find.byType(TextField).first)).controller!.text, isEmpty);
  });

  testWidgets('unchecking forgets the stored email immediately', (tester) async {
    SharedPreferences.setMockInitialValues({RememberedUsername.preferenceKey: _remembered});
    final user = _FakeUserDataProvider();

    await _pumpLogin(tester, user);
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();

    expect(_checkbox(tester).value, isFalse);
    expect(await RememberedUsername.read(), isNull);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(RememberedUsername.preferenceKey), isNull);
  });

  testWidgets('the label toggles the checkbox too', (tester) async {
    final user = _FakeUserDataProvider();

    await _pumpLogin(tester, user);
    await tester.tap(find.text('Remember username'));
    await tester.pumpAndSettle();

    expect(_checkbox(tester).value, isTrue);
  });

  for (final remember in [false, true]) {
    testWidgets('a delayed preferences read preserves the user choice: $remember', (tester) async {
      final store = _DelayedPreferences(remember ? {} : {'flutter.${RememberedUsername.preferenceKey}': _remembered});
      SharedPreferences.resetStatic();
      SharedPreferencesStorePlatform.instance = store;
      final user = _FakeUserDataProvider();

      await _pumpLogin(tester, user);
      await tester.enterText(find.byType(TextField).first, _remembered);
      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      if (!remember) {
        await tester.tap(find.byType(Checkbox));
        await tester.pump();
      }
      store.readGate.complete();
      await tester.pumpAndSettle();

      expect(_checkbox(tester).value, remember);
      expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, _remembered);
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      expect(await RememberedUsername.read(), remember ? _remembered : null);
    });
  }

  testWidgets('submitting with the box checked stores the normalized email', (tester) async {
    final user = _FakeUserDataProvider();

    await _pumpLogin(tester, user);
    await tester.enterText(find.byType(TextField).first, '  CJGibson@UCSD.EDU ');
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();

    expect(user.loginCalls, 1);
    expect(await RememberedUsername.read(), _remembered);
  });

  testWidgets('submitting with the box unchecked stores nothing', (tester) async {
    final user = _FakeUserDataProvider();

    await _pumpLogin(tester, user);
    await tester.enterText(find.byType(TextField).first, _remembered);
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();

    expect(user.loginCalls, 1);
    expect(await RememberedUsername.read(), isNull);
  });

  testWidgets('a blank email does not wipe an existing remembered address', (tester) async {
    SharedPreferences.setMockInitialValues({RememberedUsername.preferenceKey: _remembered});
    final user = _FakeUserDataProvider();

    await _pumpLogin(tester, user);
    await tester.enterText(find.byType(TextField).first, '');
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();

    expect(await RememberedUsername.read(), _remembered);
  });
}

Checkbox _checkbox(WidgetTester tester) => tester.widget<Checkbox>(find.byType(Checkbox));

Future<void> _pumpLogin(WidgetTester tester, UserDataProvider user) async {
  await tester.pumpWidget(
    ChangeNotifierProvider<UserDataProvider>.value(
      value: user,
      child: MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        home: Scaffold(body: Login()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _DelayedPreferences extends InMemorySharedPreferencesStore {
  _DelayedPreferences(Map<String, Object> values) : super.withData(values);
  final readGate = Completer<void>();

  @override
  Future<Map<String, Object>> getAll() async {
    await readGate.future;
    return super.getAll();
  }
}

class _FakeUserDataProvider extends UserDataProvider {
  int loginCalls = 0;

  @override
  bool get isLoading => false;

  @override
  bool get isLoggedIn => false;

  @override
  Future manualLogin(String username, String password) async {
    loginCalls++;
    return true;
  }
}
