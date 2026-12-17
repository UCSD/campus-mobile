import 'dart:io';

import 'package:campus_mobile_experimental/core/models/authentication.dart';
import 'package:campus_mobile_experimental/core/models/classes.dart';
import 'package:campus_mobile_experimental/core/models/term.dart';
import 'package:campus_mobile_experimental/core/providers/classes.dart';
import 'package:campus_mobile_experimental/core/providers/user.dart';
import 'package:campus_mobile_experimental/core/services/classes.dart';
import 'package:campus_mobile_experimental/core/utils/api_refresh_policy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory hiveDirectory;
  late DateTime now;
  late _FakeClassScheduleService service;
  late _FakeUser user;
  late ClassScheduleDataProvider provider;

  setUp(() async {
    hiveDirectory = await Directory.systemTemp.createTemp('classes_test_');
    Hive.init(hiveDirectory.path);
    now = DateTime(2026, 1, 1, 12);
    service = _FakeClassScheduleService();
    user = _FakeUser();
    provider = ClassScheduleDataProvider(service: service, policy: ApiRefreshPolicy.forTesting(), clock: () => now)
      ..userDataProvider = user;
  });

  tearDown(() async {
    provider.dispose();
    user.dispose();
    await Hive.close();
    if (hiveDirectory.existsSync()) await hiveDirectory.delete(recursive: true);
  });

  test('automatically refreshes classes at most once every thirty minutes', () async {
    await provider.fetchData();
    expect(service.termCalls, 1);
    expect(service.grCalls, 1);
    expect(service.unCalls, 1);
    expect(provider.isLoading, isFalse);

    now = now.add(const Duration(minutes: 29, seconds: 59));
    await provider.fetchData();
    expect(service.termCalls, 1);
    expect(service.grCalls, 1);
    expect(service.unCalls, 1);
    expect(provider.isLoading, isFalse);

    now = now.add(const Duration(seconds: 1));
    await provider.fetchData();
    expect(service.termCalls, 2);
    expect(service.grCalls, 2);
    expect(service.unCalls, 2);
  });

  test('manual reload bypasses the limit and restarts the automatic window', () async {
    await provider.fetchData();
    now = now.add(const Duration(minutes: 1));

    await provider.reload('classes');
    expect(service.termCalls, 2);

    await provider.fetchData();
    expect(service.termCalls, 2);

    now = now.add(const Duration(minutes: 30));
    await provider.fetchData();
    expect(service.termCalls, 3);
  });

  test('session reset clears the refresh window', () async {
    await provider.fetchData();
    now = now.add(const Duration(minutes: 1));

    await provider.reset();
    await provider.fetchData();

    expect(service.termCalls, 2);
  });

  test('logged-out calls do not consume the refresh window', () async {
    user.loggedIn = false;
    await provider.fetchData();
    expect(service.termCalls, 0);

    user.loggedIn = true;
    await provider.fetchData();
    expect(service.termCalls, 1);
  });
}

class _FakeUser extends UserDataProvider {
  bool loggedIn = true;

  @override
  bool get isLoggedIn => loggedIn;

  @override
  AuthenticationModel get authenticationModel => AuthenticationModel(accessToken: 'token');
}

class _FakeClassScheduleService extends ClassScheduleService {
  int termCalls = 0;
  int grCalls = 0;
  int unCalls = 0;

  @override
  Future<bool> fetchAcademicTerm() async {
    termCalls++;
    return true;
  }

  @override
  Future<bool> fetchGRCourses(Map<String, String> headers, String term) async {
    grCalls++;
    return true;
  }

  @override
  Future<bool> fetchUNCourses(Map<String, String> headers, String term) async {
    unCalls++;
    return true;
  }

  @override
  AcademicTermModel? get academicTermModel => AcademicTermModel(termCode: 'WI26', termName: 'Winter 2026');

  @override
  ClassScheduleModel get grData => ClassScheduleModel(data: []);

  @override
  ClassScheduleModel get unData => ClassScheduleModel(
    data: [
      ClassData(
        courseTitle: 'CSE 101',
        enrollmentStatus: 'Booked',
        sectionData: [SectionData(section: 'A', time: '10:00-10:50', days: 'MO')],
      ),
    ],
  );
}
