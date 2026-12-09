import 'package:campus_mobile_experimental/core/services/remembered_username.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('normalize trims, lowercases, and keeps the ucsd.edu suffix', () {
    expect(RememberedUsername.normalize('  CjGibson@UCSD.EDU '), 'cjgibson@ucsd.edu');
    expect(RememberedUsername.normalize('cjgibson@ucsd.edu trailing junk'), 'cjgibson@ucsd.edu');
    expect(RememberedUsername.normalize('cjgibson'), 'cjgibson');
    expect(RememberedUsername.normalize('   '), '');
  });

  test('nothing stored reads back as null', () async {
    expect(await RememberedUsername.read(), isNull);
  });

  test('a saved username reads back normalized', () async {
    await RememberedUsername.save('  CJGibson@UCSD.EDU ');

    expect(await RememberedUsername.read(), 'cjgibson@ucsd.edu');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(RememberedUsername.preferenceKey), 'cjgibson@ucsd.edu');
  });

  test('saving blank input never replaces an existing username', () async {
    await RememberedUsername.save('cjgibson@ucsd.edu');
    await RememberedUsername.save('   ');

    expect(await RememberedUsername.read(), 'cjgibson@ucsd.edu');
  });

  test('clear forgets the username', () async {
    await RememberedUsername.save('cjgibson@ucsd.edu');

    await RememberedUsername.clear();

    expect(await RememberedUsername.read(), isNull);
  });

  test('a whitespace-only stored value counts as not remembered', () async {
    SharedPreferences.setMockInitialValues({RememberedUsername.preferenceKey: '   '});

    expect(await RememberedUsername.read(), isNull);
  });
}
