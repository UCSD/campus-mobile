import 'package:campus_mobile_experimental/core/models/employee_id.dart';
import 'package:campus_mobile_experimental/core/providers/user.dart';
import 'package:campus_mobile_experimental/core/services/employee_id.dart';
import 'package:campus_mobile_experimental/core/utils/api_refresh_policy.dart';
import 'package:flutter/material.dart';

class EmployeeIdDataProvider extends ChangeNotifier {
  EmployeeIdDataProvider({EmployeeIdService? service, ApiRefreshPolicy? policy, DateTime Function()? clock})
    : _employeeIdService = service ?? EmployeeIdService(),
      _clock = clock ?? DateTime.now,
      _refreshGate = ApiRefreshGate(
        () => (policy ?? ApiRefreshPolicy.instance).intervalFor(ApiRefreshFeature.staffId),
        clock: clock,
      );

  /// STATES
  bool _isLoading = false;
  bool _disposed = false;
  DateTime? _lastUpdated;
  String? _error;

  /// MODELS
  EmployeeIdModel? _employeeIdModel;

  /// PROVIDERS
  UserDataProvider? _userDataProvider;

  /// SERVICES
  final EmployeeIdService _employeeIdService;
  final ApiRefreshGate _refreshGate;
  final DateTime Function() _clock;
  (String?, String)? _session;
  int _sessionGeneration = 0;

  (String?, String)? get _authenticatedSession {
    final user = _userDataProvider;
    if (user == null || !user.isLoggedIn) return null;
    final auth = user.authenticationModel;
    if (auth.accessToken == null || auth.accessToken!.isEmpty) return null;
    return (auth.pid, auth.accessToken!);
  }

  bool get hasUsableContent =>
      _employeeIdModel != null &&
      _hasValue(_employeeIdModel!.employeePreferredDisplayName) &&
      _hasValue(_employeeIdModel!.employeeId) &&
      _hasValue(_employeeIdModel!.barcode);

  bool _hasValue(dynamic value) => value != null && value.toString().isNotEmpty;

  void _handleSessionChange() {
    final session = _authenticatedSession;
    if (session == _session) return;
    final sameAccount = session != null && _session != null && session.$1 != null && session.$1 == _session!.$1;
    _session = session;
    _sessionGeneration++;
    _isLoading = false;
    if (!sameAccount) {
      _employeeIdModel = null;
      _lastUpdated = null;
      _error = null;
    }
    if (!sameAccount || !hasUsableContent) _refreshGate.reset();
  }

  Future<void> fetchData({bool force = false}) async {
    if (_disposed || _isLoading) return;
    final session = _authenticatedSession;
    if (session == null || !_refreshGate.tryAcquire(force: force)) return;

    final generation = _sessionGeneration;
    _isLoading = true;
    _error = null;
    notifyListeners();

    final Map<String, String> header = {'Authorization': 'Bearer ${session.$2}'};
    var profileFetched = false;
    String? fetchError;

    try {
      profileFetched = await _employeeIdService.fetchEmployeeIdProfile(header);
      fetchError = _employeeIdService.error?.toString();
    } catch (e) {
      fetchError = e.toString();
    }

    if (_disposed || generation != _sessionGeneration) return;
    if (profileFetched) {
      _employeeIdModel = _employeeIdService.employeeIdModel; // Fetch Profile
      _lastUpdated = _clock();
    } else {
      _error = fetchError ?? 'An error occurred, please try again.';
    }

    _isLoading = false;
    notifyListeners();
  }

  /// SIMPLE SETTERS
  set userDataProvider(UserDataProvider value) {
    _userDataProvider = value;
    _handleSessionChange();
  }

  /// SIMPLE GETTERS
  get isLoading => _isLoading;
  get error => _error;
  get lastUpdated => _lastUpdated;
  EmployeeIdModel? get employeeIdModel => _employeeIdModel;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
