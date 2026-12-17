import 'dart:async';
import 'package:campus_mobile_experimental/core/models/authentication.dart';
import 'package:campus_mobile_experimental/core/models/student_id_name.dart';
import 'package:campus_mobile_experimental/core/models/student_id_photo.dart';
import 'package:campus_mobile_experimental/core/models/student_id_profile.dart';
import 'package:campus_mobile_experimental/core/providers/student_id.dart';
import 'package:campus_mobile_experimental/core/providers/user.dart';
import 'package:campus_mobile_experimental/core/services/student_id.dart';
import 'package:campus_mobile_experimental/core/utils/api_refresh_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('user-profile pid is read as TSN and preserves leading zeroes', () {
    expect(studentIdTsnFromJson('{"pid":"001234567"}'), '001234567');
    expect(studentIdTsnFromJson('{"pid":" 001234567 "}'), '001234567');
    expect(studentIdTsnFromJson('{}'), isEmpty);
    expect(studentIdTsnFromJson('{"pid":null}'), isEmpty);
    expect(studentIdTsnFromJson('{"pid":123456789}'), isEmpty);
  });

  test('TSN alone is usable when barcode, name and photo fail', () async {
    final service = FakeStudentIdService()..tsnValue = '001234567';
    final provider = StudentIdDataProvider(service: service)..userDataProvider = TestUser();
    addTearDown(provider.dispose);
    await provider.whenSettled();
    expect(provider.tsn, '001234567');
    expect(provider.hasUsableContent, isTrue);
    expect(provider.hasName, isFalse);
    expect(provider.hasBarcode, isFalse);
    expect(provider.hasPhoto, isFalse);
  });

  test('missing TSN retries independently of failed photo recovery', () async {
    final service = FakeStudentIdService()
      ..barcode = '21822059918849'
      ..name = 'Sample';
    final provider = StudentIdDataProvider(service: service)..userDataProvider = TestUser();
    addTearDown(provider.dispose);
    await provider.whenSettled();
    expect(provider.tsnError, isNotNull);
    service.tsnValue = '001234567';
    provider.fetchTsn();
    await provider.whenSettled();
    expect(provider.tsn, '001234567');
    expect(service.tsnCalls, 2);
    expect(service.photoCalls, 1);
    expect(service.profileCalls, 1);
    service.tsnValue = '';
    provider.fetchTsn();
    await provider.whenSettled();
    provider.fetchData();
    await provider.whenSettled();
    expect(service.tsnCalls, 4);
    expect(service.photoCalls, 2);
  });

  test('failed and incomplete refreshes retain TSN and allow recovery', () async {
    final service = FakeStudentIdService()..tsnValue = '001234567';
    final provider = StudentIdDataProvider(service: service)..userDataProvider = TestUser();
    addTearDown(provider.dispose);
    await provider.whenSettled();
    service.tsnPending = Completer<String>();
    provider.fetchTsn();
    expect(provider.isTsnLoading, isTrue);
    expect(provider.tsn, '001234567');
    service.tsnPending!.completeError(StateError('Failed refresh'));
    await provider.whenSettled();
    expect(provider.tsn, '001234567');
    expect(provider.tsnError, isNotNull);
    service.tsnPending = null;
    service.tsnValue = '';
    provider.fetchTsn();
    await provider.whenSettled();
    expect(provider.tsn, '001234567');
    expect(provider.tsnError, isNotNull);
    service.tsnValue = '009876543';
    provider.fetchTsn();
    await provider.whenSettled();
    expect(provider.tsn, '009876543');
    expect(provider.tsnError, isNull);
  });

  test('explicit reload retains cached TSN until a different successful response arrives', () async {
    final service = FakeStudentIdService()..tsnValue = '001234567';
    final provider = StudentIdDataProvider(service: service)..userDataProvider = TestUser();
    addTearDown(provider.dispose);
    await provider.whenSettled();
    final displayedValues = [provider.tsn];
    provider.addListener(() {
      if (displayedValues.last != provider.tsn) displayedValues.add(provider.tsn);
    });

    service.tsnPending = Completer<String>();
    provider.reload();
    expect(service.tsnCalls, 2);
    expect(service.profileCalls, 2);
    expect(service.photoCalls, 2);
    expect(provider.isTsnLoading, isTrue);
    expect(provider.tsn, '001234567');
    service.tsnPending!.complete('001234567');
    await provider.whenSettled();
    expect(displayedValues, ['001234567']);
    expect(provider.tsnError, isNull);

    service.tsnPending = Completer<String>();
    provider.reload();
    expect(provider.tsn, '001234567');
    service.tsnPending!.complete('009876543');
    await provider.whenSettled();
    expect(provider.tsn, '009876543');
    expect(displayedValues, ['001234567', '009876543']);

    service.tsnPending = Completer<String>();
    provider.reload();
    service.tsnPending!.completeError(StateError('Failed reload'));
    await provider.whenSettled();
    expect(provider.tsn, '009876543');
    expect(provider.tsnError, isNotNull);

    service.tsnPending = null;
    service.tsnValue = '';
    provider.reload();
    await provider.whenSettled();
    expect(provider.tsn, '009876543');
    expect(displayedValues, ['001234567', '009876543']);
  });

  test('repeated explicit reloads share the active TSN request', () async {
    final service = FakeStudentIdService()..tsnValue = '001234567';
    final provider = StudentIdDataProvider(service: service)..userDataProvider = TestUser();
    addTearDown(provider.dispose);
    await provider.whenSettled();
    service.tsnPending = Completer<String>();
    provider.reload();
    provider.reload();
    expect(service.tsnCalls, 2);
    expect(provider.tsn, '001234567');
    service.tsnPending!.complete('009876543');
    await provider.whenSettled();
    expect(provider.tsn, '009876543');
  });

  testWidgets('reload timeout and its late response retain the cached TSN', (tester) async {
    final service = FakeStudentIdService()..tsnValue = '001234567';
    final provider = StudentIdDataProvider(service: service)..userDataProvider = TestUser();
    addTearDown(provider.dispose);
    await provider.whenSettled();
    service.tsnPending = Completer<String>();
    provider.reload();
    await tester.pump(const Duration(seconds: 61));
    expect(provider.isTsnLoading, isFalse);
    expect(provider.tsnError, isNotNull);
    expect(provider.tsn, '001234567');
    service.tsnPending!.complete('009876543');
    await tester.pump();
    expect(provider.tsn, '001234567');
  });

  test('sign-out clears TSN and stale responses cannot cross accounts', () async {
    final service = FakeStudentIdService()..tsnPending = Completer<String>();
    final oldRequest = service.tsnPending!;
    final user = TestUser();
    final provider = StudentIdDataProvider(service: service)..userDataProvider = user;
    addTearDown(provider.dispose);
    user.setSession(null);
    expect(provider.tsn, isEmpty);
    expect(provider.hasAuthenticatedSession, isFalse);
    service.tsnPending = Completer<String>();
    user.setSession('account-b');
    oldRequest.complete('OLD-TSN');
    service.tsnPending!.complete('NEW-TSN');
    await provider.whenSettled();
    expect(provider.tsn, 'NEW-TSN');
    user.setSession(null);
    expect(provider.tsn, isEmpty);
  });

  test('token refresh for the same account retains TSN while reloading after the limit', () async {
    var now = DateTime(2026, 1, 1, 12);
    final service = FakeStudentIdService()..tsnValue = '001234567';
    final user = TestUser();
    final provider = StudentIdDataProvider(service: service, policy: ApiRefreshPolicy.forTesting(), clock: () => now)
      ..userDataProvider = user;
    addTearDown(provider.dispose);
    await provider.whenSettled();
    now = now.add(const Duration(hours: 1));
    service.tsnPending = Completer<String>();
    user.setSession('account-a');
    expect(provider.tsn, '001234567');
    expect(provider.isTsnLoading, isTrue);
    service.tsnPending!.complete('009876543');
    await provider.whenSettled();
    expect(provider.tsn, '009876543');
  });

  test('automatic refreshes are limited to once per hour while manual reloads bypass the limit', () async {
    var now = DateTime(2026, 1, 1, 12);
    final service = FakeStudentIdService()..tsnValue = '001234567';
    final user = TestUser();
    final provider = StudentIdDataProvider(service: service, policy: ApiRefreshPolicy.forTesting(), clock: () => now)
      ..userDataProvider = user;
    addTearDown(provider.dispose);
    await provider.whenSettled();
    expect(service.tsnCalls, 1);

    now = now.add(const Duration(minutes: 59));
    user.setToken('test-token-b');
    await provider.whenSettled();
    expect(service.tsnCalls, 1);
    expect(provider.tsn, '001234567');

    now = now.add(const Duration(minutes: 1));
    user.setToken('test-token-c');
    await provider.whenSettled();
    expect(service.tsnCalls, 2);

    now = now.add(const Duration(minutes: 1));
    provider.reload();
    await provider.whenSettled();
    expect(service.tsnCalls, 3);

    user.setToken('test-token-d');
    await provider.whenSettled();
    expect(service.tsnCalls, 3);

    now = now.add(const Duration(hours: 1));
    user.setToken('test-token-e');
    await provider.whenSettled();
    expect(service.tsnCalls, 4);
  });

  test('account changes reset the refresh window', () async {
    var now = DateTime(2026, 1, 1, 12);
    final service = FakeStudentIdService()..tsnValue = '001234567';
    final user = TestUser();
    final provider = StudentIdDataProvider(service: service, policy: ApiRefreshPolicy.forTesting(), clock: () => now)
      ..userDataProvider = user;
    addTearDown(provider.dispose);
    await provider.whenSettled();
    expect(service.tsnCalls, 1);

    now = now.add(const Duration(minutes: 1));
    user.setSession('account-b');
    await provider.whenSettled();
    expect(service.tsnCalls, 2);

    now = now.add(const Duration(minutes: 1));
    user.setSession(null);
    user.setSession('account-c');
    await provider.whenSettled();
    expect(service.tsnCalls, 3);
  });

  test('repeated TSN retries share an active request', () async {
    final service = FakeStudentIdService()..tsnPending = Completer<String>();
    final provider = StudentIdDataProvider(service: service)..userDataProvider = TestUser();
    addTearDown(provider.dispose);
    provider.fetchTsn();
    provider.fetchTsn();
    expect(service.tsnCalls, 1);
    service.tsnPending!.complete('001234567');
    await provider.whenSettled();
    expect(provider.tsn, '001234567');
  });
}

class TestUser extends UserDataProvider {
  AuthenticationModel auth = AuthenticationModel(pid: 'account-a', accessToken: 'test-token-a');
  @override
  bool get isLoggedIn => auth.accessToken != null;
  @override
  AuthenticationModel get authenticationModel => auth;
  void setSession(String? account) {
    auth = AuthenticationModel(pid: account, accessToken: account == null ? null : 'test-token-$account');
    notifyListeners();
  }

  void setToken(String token) {
    auth = AuthenticationModel(pid: auth.pid, accessToken: token);
    notifyListeners();
  }
}

class FakeStudentIdService extends StudentIdService {
  String tsnValue = '';
  String barcode = '';
  String name = '';
  Completer<String>? tsnPending;
  int tsnCalls = 0;
  int photoCalls = 0;
  int profileCalls = 0;
  @override
  Future<String> fetchStudentIdTsn(Map<String, String> headers) async {
    tsnCalls++;
    return tsnPending == null ? tsnValue : tsnPending!.future;
  }

  @override
  Future<StudentIdProfileModel> fetchStudentIdProfile(Map<String, String> headers) async {
    profileCalls++;
    return StudentIdProfileModel(barcode: barcode);
  }

  @override
  Future<StudentIdNameModel> fetchStudentIdName(Map<String, String> headers) async =>
      StudentIdNameModel(firstName: name);
  @override
  Future<StudentIdPhotoModel> fetchStudentIdPhoto(Map<String, String> headers) async {
    photoCalls++;
    throw StateError('Photo unavailable');
  }
}
