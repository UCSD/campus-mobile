import 'package:campus_mobile_experimental/ui/triton_credits/credit.dart';
import 'package:campus_mobile_experimental/ui/triton_credits/credit_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (value, expected) in <(dynamic, String)>[
    ('Alice', 'Alice'),
    (['Alice'], 'Alice'),
    (['Alice', 'Bob'], 'Alice and Bob'),
    (['Alice', 'Bob', 'Carol'], 'Alice, Bob, and Carol'),
    (['Carol', 'Alice', 'Bob', 'Dana'], 'Carol, Alice, Bob, and Dana'),
  ]) {
    test('credit parses developer names $value', () {
      final entry = Credit.fromJson({
        'feature': 'Feature X',
        'ideaOwner': 'Suggester',
        'devName': value,
        'date': '2026-10-02',
      });

      expect(entry.devName, expected);
      expect(entry.description, 'Suggested by Suggester and implemented by $expected on October 2, 2026.');
    });
  }

  test('credit rejects an empty developer array', () {
    expect(
      () => Credit.fromJson({
        'feature': 'Feature X',
        'ideaOwner': 'Suggester',
        'devName': <String>[],
        'date': '2026-10-02',
      }),
      throwsFormatException,
    );
  });

  test('bundled credits contain complete attribution and calendar dates', () async {
    final entries = await loadCredits();
    expect(entries, isNotEmpty);
    for (final entry in entries) {
      for (final value in [entry.feature, entry.ideaOwner, entry.devName]) {
        expect(value.trim(), isNotEmpty);
        expect(value, isNot(contains('TODO')));
      }
      expect(entry.date, DateTime(entry.date.year, entry.date.month, entry.date.day));
    }
  });

  test('credit generates attribution with the suggester, developer, and date', () {
    final entry = Credit(
      feature: 'Triton Credits',
      ideaOwner: 'Kristhian Ortiz',
      devName: 'Prisha Jain',
      date: DateTime(2026, 10, 2),
    );

    expect(entry.description, 'Suggested by Kristhian Ortiz and implemented by Prisha Jain on October 2, 2026.');
  });

  test('credit preserves the supplied calendar date for UTC values', () {
    final entry = Credit(feature: 'Feature X', ideaOwner: 'Y', devName: 'Z', date: DateTime.utc(2026, 1, 1));

    expect(entry.description, 'Suggested by Y and implemented by Z on January 1, 2026.');
  });

  test('credit formats leap-day dates', () {
    final entry = Credit(feature: 'Feature X', ideaOwner: 'Y', devName: 'Z', date: DateTime(2024, 2, 29));

    expect(entry.description, 'Suggested by Y and implemented by Z on February 29, 2024.');
  });
}
