import 'package:campus_mobile_experimental/core/models/cards.dart';
import 'package:campus_mobile_experimental/core/models/student_id_name.dart';
import 'package:campus_mobile_experimental/core/models/student_id_profile.dart';
import 'package:campus_mobile_experimental/core/models/user_profile.dart';
import 'package:campus_mobile_experimental/core/providers/cards.dart';
import 'package:campus_mobile_experimental/core/providers/student_id.dart';
import 'package:campus_mobile_experimental/core/providers/user.dart';
import 'package:campus_mobile_experimental/ui/student_id/student_id_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('dual-role student sees Student instead of the API Staff label', (tester) async {
    await _pumpCard(tester, classification: 'Staff', isStudent: true);

    expect(find.text('Student'), findsOneWidget);
    expect(find.text('Staff'), findsNothing);
  });

  testWidgets('active student card in the card list overrides a Faculty label', (tester) async {
    await _pumpCard(tester, classification: 'Faculty', includeStudentCard: true);

    expect(find.text('Student'), findsOneWidget);
    expect(find.text('Faculty'), findsNothing);
  });

  testWidgets('inactive student card does not override the API classification', (tester) async {
    await _pumpCard(tester, classification: 'Staff', includeStudentCard: true, studentCardActive: false);

    expect(find.text('Staff'), findsOneWidget);
    expect(find.text('Student'), findsNothing);
  });

  testWidgets('staff-only user keeps the API classification', (tester) async {
    await _pumpCard(tester, classification: 'Staff');

    expect(find.text('Staff'), findsOneWidget);
    expect(find.text('Student'), findsNothing);
  });

  testWidgets('student card preserves a specific academic classification', (tester) async {
    await _pumpCard(tester, classification: 'Undergraduate', isStudent: true);

    expect(find.text('Undergraduate'), findsOneWidget);
    expect(find.text('Student'), findsNothing);
  });
}

Future<void> _pumpCard(
  WidgetTester tester, {
  required String classification,
  bool isStudent = false,
  bool includeStudentCard = false,
  bool studentCardActive = true,
}) async {
  final studentId = _FakeStudentIdProvider(
    StudentIdProfileModel.fromJson({'Classification_Type': classification, 'Barcode': '1234567890'}),
  );
  final cards = CardsDataProvider()..cardStates['student_id'] = true;
  if (includeStudentCard) {
    cards.availableCards['student_id'] = CardsModel(
      cardActive: studentCardActive,
      initialURL: '',
      isWebCard: false,
      requireAuth: true,
      titleText: 'Student ID',
    );
  }
  final user = _FakeUserProvider(isStudent: isStudent);
  addTearDown(studentId.dispose);
  addTearDown(cards.dispose);
  addTearDown(user.dispose);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<StudentIdDataProvider>.value(value: studentId),
        ChangeNotifierProvider<CardsDataProvider>.value(value: cards),
        ChangeNotifierProvider<UserDataProvider>.value(value: user),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: StudentIdCard()),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _FakeStudentIdProvider extends StudentIdDataProvider {
  _FakeStudentIdProvider(this._profile);

  final StudentIdProfileModel _profile;

  @override
  StudentIdProfileModel get studentIdProfileModel => _profile;

  @override
  StudentIdNameModel get studentIdNameModel => StudentIdNameModel(firstName: 'Alex', lastName: 'Example');

  @override
  bool get hasName => true;

  @override
  bool get hasBarcode => _profile.barcode.isNotEmpty;

  @override
  bool get hasPhoto => false;

  @override
  bool get hasUsableContent => true;

  @override
  bool get hasPendingWork => false;

  @override
  bool get isLoading => false;

  @override
  bool get isNameLoading => false;

  @override
  bool get isProfileLoading => false;

  @override
  bool get isPhotoLoading => false;

  @override
  String? get error => null;
}

class _FakeUserProvider extends UserDataProvider {
  _FakeUserProvider({required bool isStudent})
    : _profile = UserProfileModel(classifications: Classifications(student: isStudent, staff: false));

  final UserProfileModel _profile;

  @override
  UserProfileModel get userProfileModel => _profile;
}
