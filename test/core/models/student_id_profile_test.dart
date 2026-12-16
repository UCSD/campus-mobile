import 'package:campus_mobile_experimental/core/models/student_id_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('StudentIdProfileModel classification parsing', () {
    test('reads Classification_Type from the current API payload', () {
      final profile = StudentIdProfileModel.fromJson({'Classification_Type': ' Student '});

      expect(profile.classificationType, 'Student');
    });

    test('falls back to ID_Card_Classification_Type when the current key is blank', () {
      final profile = StudentIdProfileModel.fromJson({
        'Classification_Type': ' ',
        'ID_Card_Classification_Type': 'Faculty',
      });

      expect(profile.classificationType, 'Faculty');
    });

    test('prefers Classification_Type when both keys are present', () {
      final profile = StudentIdProfileModel.fromJson({
        'Classification_Type': 'Staff',
        'ID_Card_Classification_Type': 'Faculty',
      });

      expect(profile.classificationType, 'Staff');
    });

    test('ignores non-string classification values', () {
      final profile = StudentIdProfileModel.fromJson({
        'Classification_Type': false,
        'ID_Card_Classification_Type': ['Staff'],
      });

      expect(profile.classificationType, isEmpty);
    });
  });

  group('displayStudentIdClassification', () {
    test('shows Student for a student card when the API returns a non-student priority label', () {
      for (final label in ['Staff', 'Faculty', 'Affiliate', 'Employee']) {
        expect(displayStudentIdClassification(label, hasStudentCard: true), 'Student');
      }
    });

    test('preserves the API label when the user does not have a student card', () {
      expect(displayStudentIdClassification('Staff', hasStudentCard: false), 'Staff');
      expect(displayStudentIdClassification('Faculty', hasStudentCard: false), 'Faculty');
    });

    test('preserves already-student and specific academic labels', () {
      expect(displayStudentIdClassification('Student', hasStudentCard: true), 'Student');
      expect(displayStudentIdClassification('Undergraduate', hasStudentCard: true), 'Undergraduate');
      expect(displayStudentIdClassification('Graduate', hasStudentCard: true), 'Graduate');
    });

    test('normalizes case and whitespace before matching priority labels', () {
      expect(displayStudentIdClassification('  STAFF ', hasStudentCard: true), 'Student');
    });

    test('keeps an empty classification empty', () {
      expect(displayStudentIdClassification('  ', hasStudentCard: true), isEmpty);
    });
  });
}
