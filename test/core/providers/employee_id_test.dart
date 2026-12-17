import 'dart:async';

import 'package:campus_mobile_experimental/core/models/authentication.dart';
import 'package:campus_mobile_experimental/core/models/employee_id.dart';
import 'package:campus_mobile_experimental/core/providers/employee_id.dart';
import 'package:campus_mobile_experimental/core/providers/user.dart';
import 'package:campus_mobile_experimental/core/services/employee_id.dart';
import 'package:campus_mobile_experimental/core/utils/api_refresh_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DateTime now;
  late _FakeEmployeeIdService service;
  late _FakeUser user;
  late EmployeeIdDataProvider provider;

  setUp(() {
    now = DateTime(2026, 1, 1, 12);
    service = _FakeEmployeeIdService();
    user = _FakeUser();
    provider = EmployeeIdDataProvider(service: service, policy: ApiRefreshPolicy.forTesting(), clock: () => now)
      ..userDataProvider = user;
  });

  tearDown(() {
    provider.dispose();
    user.dispose();
  });

  test('automatic refreshes are limited to once per hour and update the profile timestamp', () async {
    await provider.fetchData();
    expect(service.fetchCalls, 1);
    expect(provider.employeeIdModel?.employeeId, '001234567');
    expect(provider.lastUpdated, now);
    expect(provider.error, isNull);

    now = now.add(const Duration(minutes: 59, seconds: 59));
    await provider.fetchData();
    expect(service.fetchCalls, 1);

    now = now.add(const Duration(seconds: 1));
    await provider.fetchData();
    expect(service.fetchCalls, 2);
    expect(provider.lastUpdated, now);
  });

  test('manual reload bypasses the limit and restarts the automatic window', () async {
    await provider.fetchData();
    now = now.add(const Duration(minutes: 1));

    await provider.fetchData(force: true);
    expect(service.fetchCalls, 2);

    await provider.fetchData();
    expect(service.fetchCalls, 2);

    now = now.add(const Duration(hours: 1));
    await provider.fetchData();
    expect(service.fetchCalls, 3);
  });

  test('overlapping fetches share the active request', () async {
    service.pending = Completer<bool>();
    final first = provider.fetchData();
    expect(provider.isLoading, isTrue);
    expect(service.fetchCalls, 1);

    await provider.fetchData(force: true);
    expect(service.fetchCalls, 1);

    service.pending!.complete(true);
    await first;
    expect(service.fetchCalls, 1);
    expect(provider.isLoading, isFalse);
    expect(provider.employeeIdModel?.employeeId, '001234567');
  });

  test('failed refreshes retain usable content while forced retries can recover', () async {
    service.shouldSucceed = false;
    await provider.fetchData();
    expect(provider.error, 'offline');
    expect(provider.employeeIdModel, isNull);
    expect(provider.isLoading, isFalse);

    service.shouldSucceed = true;
    await provider.fetchData(force: true);
    expect(provider.error, isNull);
    expect(provider.employeeIdModel?.employeeId, '001234567');

    now = now.add(const Duration(hours: 1));
    service.shouldSucceed = false;
    await provider.fetchData();
    expect(provider.error, 'offline');
    expect(provider.employeeIdModel?.employeeId, '001234567');
  });

  test('account changes and sign-out reset the session and refresh window', () async {
    await provider.fetchData();
    expect(service.fetchCalls, 1);

    now = now.add(const Duration(minutes: 1));
    user.setSession('account-b');
    provider.userDataProvider = user;
    await provider.fetchData();
    expect(service.fetchCalls, 2);
    expect(provider.employeeIdModel?.employeeId, '001234567');

    user.setSession(null);
    provider.userDataProvider = user;
    expect(provider.employeeIdModel, isNull);
    expect(provider.lastUpdated, isNull);
    await provider.fetchData();
    expect(service.fetchCalls, 2);

    user.setSession('account-c');
    provider.userDataProvider = user;
    await provider.fetchData();
    expect(service.fetchCalls, 3);
  });

  test('same-account token refreshes retain content and respect the limit', () async {
    await provider.fetchData();
    expect(service.fetchCalls, 1);

    now = now.add(const Duration(minutes: 30));
    user.setToken('test-token-b');
    provider.userDataProvider = user;
    await provider.fetchData();
    expect(service.fetchCalls, 1);
    expect(provider.employeeIdModel?.employeeId, '001234567');

    now = now.add(const Duration(minutes: 30));
    user.setToken('test-token-c');
    provider.userDataProvider = user;
    await provider.fetchData();
    expect(service.fetchCalls, 2);
    expect(provider.employeeIdModel?.employeeId, '001234567');
  });
}

class _FakeUser extends UserDataProvider {
  AuthenticationModel _auth = AuthenticationModel(pid: 'account-a', accessToken: 'test-token-a');

  @override
  bool get isLoggedIn => _auth.accessToken != null;

  @override
  AuthenticationModel get authenticationModel => _auth;

  void setSession(String? account) {
    _auth = AuthenticationModel(pid: account, accessToken: account == null ? null : 'test-token-$account');
  }

  void setToken(String token) {
    _auth = AuthenticationModel(pid: _auth.pid, accessToken: token);
  }
}

class _FakeEmployeeIdService extends EmployeeIdService {
  int fetchCalls = 0;
  bool shouldSucceed = true;
  Completer<bool>? pending;
  String? fetchError;

  @override
  Future<bool> fetchEmployeeIdProfile(Map<String, String> headers) async {
    fetchCalls++;
    final succeeded = pending == null ? shouldSucceed : await pending!.future;
    fetchError = succeeded ? null : 'offline';
    return succeeded;
  }

  @override
  String? get error => fetchError;

  @override
  EmployeeIdModel get employeeIdModel => EmployeeIdModel(
    employeePreferredDisplayName: 'Ada Triton',
    employeeId: '001234567',
    department: 'Information Technology Services',
    barcode: '987654321',
    classificationType: 'Staff',
  );
}
