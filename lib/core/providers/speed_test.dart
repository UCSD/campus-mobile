import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_networking.dart';
import 'package:campus_mobile_experimental/core/models/location.dart';
import 'package:campus_mobile_experimental/core/models/speed_test.dart';
import 'package:campus_mobile_experimental/core/providers/user.dart';
import 'package:campus_mobile_experimental/core/services/speed_test.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:path_provider/path_provider.dart';

enum SpeedTestPhase { download, upload }

abstract class SpeedTestState {
  const SpeedTestState();
}

class SpeedTestInitializing extends SpeedTestState {
  const SpeedTestInitializing();
}

class SpeedTestIdle extends SpeedTestState {
  const SpeedTestIdle();
}

class SpeedTestUnavailable extends SpeedTestState {
  const SpeedTestUnavailable();
}

class SpeedTestSimulated extends SpeedTestState {
  const SpeedTestSimulated();
}

class SpeedTestRunning extends SpeedTestState {
  const SpeedTestRunning({
    required this.phase,
    required this.downloadProgress,
    required this.uploadProgress,
    required this.currentSpeedMbps,
    required this.secondsElapsed,
  });

  final SpeedTestPhase phase;
  final double downloadProgress;
  final double uploadProgress;
  final double currentSpeedMbps;
  final int secondsElapsed;

  double get overallProgress {
    final progress = (downloadProgress + uploadProgress) / 2;
    if (!progress.isFinite) return 0.0;
    return progress.clamp(0.0, 1.0);
  }
}

class SpeedTestSuccess extends SpeedTestState {
  const SpeedTestSuccess({required this.downloadMbps, required this.uploadMbps});

  final double downloadMbps;
  final double uploadMbps;
}

class SpeedTestTimeout extends SpeedTestState {
  const SpeedTestTimeout({required this.downloadMbps, required this.uploadMbps, required this.downloadCompleted});

  final double downloadMbps;
  final double uploadMbps;
  final bool downloadCompleted;
}

class SpeedTestFailure extends SpeedTestState {
  const SpeedTestFailure(this.message);

  final String message;
}

class SpeedTestProvider extends ChangeNotifier {
  SpeedTestProvider({
    Dio? dio,
    SpeedTestService? service,
    Future<Directory> Function()? documentsDirectoryProvider,
    Future<bool> Function(Map<String, String> headers)? getNewToken,
    Future<dynamic> Function(String url, Map<String, String>? headers, dynamic body)? authorizedPost,
    String? Function()? loggerEndpointProvider,
    Duration timeout = defaultTimeout,
  }) : _dio = dio ?? Dio(),
       _providedService = service,
       _documentsDirectoryProvider = documentsDirectoryProvider ?? getApplicationDocumentsDirectory,
       _getNewToken = getNewToken,
       _authorizedPost = authorizedPost,
       _loggerEndpointProvider = loggerEndpointProvider,
       _timeout = timeout;

  static const Duration defaultTimeout = Duration(seconds: 30);

  final Dio _dio;
  final SpeedTestService? _providedService;
  final Future<Directory> Function() _documentsDirectoryProvider;
  final Future<bool> Function(Map<String, String> headers)? _getNewToken;
  final Future<dynamic> Function(String url, Map<String, String>? headers, dynamic body)? _authorizedPost;
  final String? Function()? _loggerEndpointProvider;
  final Duration _timeout;

  SpeedTestService? _speedTestService;
  SpeedTestModel? _speedTestModel;
  SpeedTestState _state = const SpeedTestIdle();
  Future<void>? _initialization;

  bool _isLoading = false;
  bool? _onSimulator;
  bool _isUCSDWiFi = false;
  bool _reportInProgress = false;
  bool _disposed = false;
  int _operationId = 0;

  double _percentDownloaded = 0.0;
  double _percentUploaded = 0.0;
  double? _speedDownload;
  double? _speedUpload;
  int _secondsElapsedDownload = 0;
  int _secondsElapsedUpload = 0;
  String? _error;

  CancelToken? _cancelTokenDownload;
  CancelToken? _cancelTokenUpload;
  Coordinates? _coordinates;
  UserDataProvider? _userDataProvider;
  final Stopwatch _timer = Stopwatch();
  final Map<String, String> headers = {'accept': 'application/json'};

  Map<String, dynamic>? wiFiLog;
  Map<String, String>? offloadDataHeader;

  Future<void> init() {
    if (_disposed) return Future.value();
    if (_state is SpeedTestRunning) _cancelActiveOperation();

    final activeInitialization = _initialization;
    if (activeInitialization != null) return activeInitialization;

    late final Future<void> initialization;
    initialization = _initialize().whenComplete(() {
      if (identical(_initialization, initialization)) _initialization = null;
    });
    _initialization = initialization;
    return initialization;
  }

  Future<void> _initialize() async {
    _isLoading = true;
    _error = null;
    _onSimulator = null;
    _isUCSDWiFi = false;
    _resetProgress();
    _transition(const SpeedTestInitializing());

    try {
      final service = _speedTestService ??= _providedService ?? SpeedTestService();
      if (await service.checkSimulation()) {
        if (_disposed) return;
        _onSimulator = true;
        _isLoading = false;
        _transition(const SpeedTestSimulated());
        return;
      }

      _onSimulator = false;
      final loaded = await service.fetchSignedUrls();
      if (_disposed) return;

      _speedTestModel = service.speedTestModel;
      _isLoading = false;
      if (!loaded || _speedTestModel == null) {
        _error = service.error ?? 'Unable to load the speed test configuration.';
        _transition(SpeedTestFailure(_error!));
        return;
      }

      _isUCSDWiFi = _speedTestModel!.isUCSDWifi == true;
      if (!_isUCSDWiFi) {
        _transition(const SpeedTestUnavailable());
        return;
      }
      if (!_speedTestModel!.canRunSpeedTest) {
        _error = 'The speed test configuration is incomplete.';
        _transition(SpeedTestFailure(_error!));
        return;
      }

      _transition(const SpeedTestIdle());
    } catch (exception) {
      if (_disposed) return;
      _isLoading = false;
      _isUCSDWiFi = false;
      _error = _describeError(exception);
      _transition(SpeedTestFailure(_error!));
    }
  }

  Future<void> speedTest() => startSpeedTest();

  Future<void> startSpeedTest() async {
    if (_disposed || _state is SpeedTestRunning) return;

    final activeInitialization = _initialization;
    final initialization = activeInitialization ?? init();
    await initialization;
    if (_disposed || _state is! SpeedTestIdle) return;

    final model = _speedTestModel;
    if (model == null || !model.canRunSpeedTest) {
      _isUCSDWiFi = model?.isUCSDWifi == true;
      _error = model?.isUCSDWifi == true ? 'The speed test configuration is incomplete.' : null;
      _transition(_isUCSDWiFi ? SpeedTestFailure(_error!) : const SpeedTestUnavailable());
      return;
    }

    final operationId = ++_operationId;
    _resetProgress();
    _transition(_runningState(SpeedTestPhase.download));

    try {
      await _runSpeedTest(operationId).timeout(_timeout, onTimeout: () => _handleTimeout(operationId));
    } catch (exception) {
      _failOperation(operationId, exception);
    }
  }

  Future<void> _runSpeedTest(int operationId) async {
    await _downloadSpeedTest(operationId);
    if (!_canContinue(operationId)) return;

    _timer.stop();
    _timer.reset();
    _transition(_runningState(SpeedTestPhase.upload));
    await _uploadSpeedTest(operationId);
    if (!_isCurrentPhase(operationId, SpeedTestPhase.upload)) return;

    _completeOperation(operationId);
  }

  Future<void> _downloadSpeedTest(int operationId) async {
    final url = _speedTestModel?.downloadUrl;
    if (url == null || url.isEmpty) {
      _failOperation(operationId, StateError('Speed test download URL is unavailable.'));
      return;
    }

    try {
      final directory = await _documentsDirectoryProvider();
      if (!_isCurrentPhase(operationId, SpeedTestPhase.download)) return;
      if (!await directory.exists()) await directory.create(recursive: true);
      if (!_isCurrentPhase(operationId, SpeedTestPhase.download)) return;

      final file = File('${directory.path}${Platform.pathSeparator}temp.html');
      final cancelToken = CancelToken();
      _cancelTokenDownload = cancelToken;
      _timer
        ..reset()
        ..start();

      await _dio.download(
        url,
        file.path,
        onReceiveProgress: (bytesDownloaded, totalBytes) =>
            _progressCallbackDownload(operationId, bytesDownloaded, totalBytes),
        cancelToken: cancelToken,
      );

      if (!_isCurrentPhase(operationId, SpeedTestPhase.download)) return;
      final downloadedBytes = await file.length();
      _finishPhase(operationId, SpeedTestPhase.download, downloadedBytes);
    } on DioException catch (exception) {
      if (!CancelToken.isCancel(exception)) _failOperation(operationId, exception);
    } catch (exception) {
      _failOperation(operationId, exception);
    } finally {
      if (operationId == _operationId) {
        _timer.stop();
        _cancelTokenDownload = null;
      }
    }
  }

  Future<void> _uploadSpeedTest(int operationId) async {
    final url = _speedTestModel?.uploadUrl;
    if (url == null || url.isEmpty) {
      _failOperation(operationId, StateError('Speed test upload URL is unavailable.'));
      return;
    }

    try {
      final directory = await _documentsDirectoryProvider();
      if (!_isCurrentPhase(operationId, SpeedTestPhase.upload)) return;

      final file = File('${directory.path}${Platform.pathSeparator}temp.html');
      if (!await file.exists()) {
        _failOperation(operationId, StateError('Speed test download file is unavailable.'));
        return;
      }

      final fileLength = await file.length();
      final multipartFile = await MultipartFile.fromFile(file.path, filename: 'temp.html');
      if (!_isCurrentPhase(operationId, SpeedTestPhase.upload)) return;

      final formData = FormData.fromMap({'file': multipartFile});
      final cancelToken = CancelToken();
      _cancelTokenUpload = cancelToken;
      _timer
        ..reset()
        ..start();

      await _dio.put(
        url,
        data: formData,
        onSendProgress: (bytesUploaded, totalBytes) => _progressCallbackUpload(operationId, bytesUploaded, totalBytes),
        cancelToken: cancelToken,
      );

      if (!_isCurrentPhase(operationId, SpeedTestPhase.upload)) return;
      _finishPhase(operationId, SpeedTestPhase.upload, fileLength);
    } on DioException catch (exception) {
      if (!CancelToken.isCancel(exception)) _failOperation(operationId, exception);
    } catch (exception) {
      _failOperation(operationId, exception);
    } finally {
      if (operationId == _operationId) {
        _timer.stop();
        _cancelTokenUpload = null;
      }
    }
  }

  void _progressCallbackDownload(int operationId, int bytesDownloaded, int totalBytes) {
    if (!_isCurrentPhase(operationId, SpeedTestPhase.download)) return;
    _secondsElapsedDownload = _timer.elapsed.inSeconds;
    _speedDownload = _safeMbps(bytesDownloaded);
    _percentDownloaded = _safeProgress(bytesDownloaded, totalBytes);
    _transition(_runningState(SpeedTestPhase.download));
  }

  void _progressCallbackUpload(int operationId, int bytesUploaded, int totalBytes) {
    if (!_isCurrentPhase(operationId, SpeedTestPhase.upload)) return;
    _secondsElapsedUpload = _timer.elapsed.inSeconds;
    _speedUpload = _safeMbps(bytesUploaded);
    _percentUploaded = _safeProgress(bytesUploaded, totalBytes);
    _transition(_runningState(SpeedTestPhase.upload));
  }

  void _finishPhase(int operationId, SpeedTestPhase phase, int bytesTransferred) {
    if (!_isCurrentPhase(operationId, phase)) return;

    if (phase == SpeedTestPhase.download) {
      _secondsElapsedDownload = _timer.elapsed.inSeconds;
      _percentDownloaded = 1.0;
      _speedDownload = _safeMbps(bytesTransferred);
    } else {
      _secondsElapsedUpload = _timer.elapsed.inSeconds;
      _percentUploaded = 1.0;
      _speedUpload = _safeMbps(bytesTransferred);
    }
    _transition(_runningState(phase));
  }

  void _completeOperation(int operationId) {
    if (!_canContinue(operationId)) return;

    final downloadMbps = _speedDownload ?? 0.0;
    final uploadMbps = _speedUpload ?? 0.0;
    _operationId++;
    cancelDownload();
    cancelUpload();
    _timer.stop();
    _speedTestModel
      ?..downloadSpeed = downloadMbps
      ..uploadSpeed = uploadMbps;
    _transition(SpeedTestSuccess(downloadMbps: downloadMbps, uploadMbps: uploadMbps));
    unawaited(sendNetworkDiagnostics());
  }

  void _handleTimeout(int operationId) {
    if (!_canContinue(operationId)) return;

    final timeoutState = SpeedTestTimeout(
      downloadMbps: _speedDownload ?? 0.0,
      uploadMbps: _speedUpload ?? 0.0,
      downloadCompleted: _percentDownloaded >= 1.0,
    );
    _operationId++;
    cancelDownload();
    cancelUpload();
    _timer.stop();
    _transition(timeoutState);
    unawaited(sendNetworkDiagnostics());
  }

  void _failOperation(int operationId, Object exception) {
    if (!_canContinue(operationId)) return;

    _operationId++;
    cancelDownload();
    cancelUpload();
    _timer.stop();
    _error = _describeError(exception);
    _transition(SpeedTestFailure(_error!));
  }

  void cancelSpeedTest() {
    if (_disposed || _state is! SpeedTestRunning) return;
    _operationId++;
    cancelDownload();
    cancelUpload();
    _timer.stop();
    _resetProgress();
    _transition(_isUCSDWiFi ? const SpeedTestIdle() : const SpeedTestUnavailable());
  }

  void cancelDownload() {
    final token = _cancelTokenDownload;
    if (token != null && !token.isCancelled) token.cancel('cancelled');
    _cancelTokenDownload = null;
  }

  void cancelUpload() {
    final token = _cancelTokenUpload;
    if (token != null && !token.isCancelled) token.cancel('cancelled');
    _cancelTokenUpload = null;
  }

  Future<bool> sendNetworkDiagnostics([num? lastSpeed]) async {
    final model = _speedTestModel;
    if (_disposed || model == null) return false;

    final log = _baseLog(model)
      ..['DownloadSpeed'] = _formatLogNumber(lastSpeed?.toDouble() ?? _speedDownload ?? 0.0)
      ..['UploadSpeed'] = _formatLogNumber(_speedUpload ?? 0.0);
    wiFiLog = log;
    return _sendLog('WIFI', log);
  }

  Future<bool> reportIssue() async {
    final model = _speedTestModel;
    final hasCompletedTest = _state is SpeedTestSuccess || _state is SpeedTestTimeout;
    if (_disposed || _reportInProgress || !hasCompletedTest || model == null) return false;

    _reportInProgress = true;
    try {
      final user = _userDataProvider;
      final report = _baseLog(model)
        ..['userId'] = user?.userProfileModel.pid ?? ''
        ..['userLogin'] = user?.userProfileModel.username ?? ''
        ..['DownloadSpeed'] = _formatLogNumber(_speedDownload ?? 0.0)
        ..['UploadSpeed'] = _formatLogNumber(_speedUpload ?? 0.0);
      wiFiLog = report;
      return await _sendLog('WIFIREPORT', report);
    } finally {
      _reportInProgress = false;
    }
  }

  Map<String, dynamic> _baseLog(SpeedTestModel model) => {
    'Platform': model.platform,
    'SSID': model.ssid,
    'BSSID': model.bssid,
    'IPAddress': model.ipAddress,
    'MacAddress': model.macAddress,
    'LinkSpeed': model.linkSpeed,
    'SignalStrength': model.signalStrength,
    'Frequency': model.frequency,
    'NetworkID': model.networkID,
    'IsHiddenSSID': model.isHiddenSSID,
    'RouterIP': model.routerIP,
    'Channel': model.channel,
    'Latitude': _coordinates?.lat?.toString() ?? '',
    'Longitude': _coordinates?.lon?.toString() ?? '',
    'TimeStamp': model.timeStamp,
  };

  Future<bool> _sendLog(String type, Map<String, dynamic> log) async {
    final endpoint = _resolveLoggerEndpoint();
    if (endpoint == null) return false;
    final url = '$endpoint?type=$type';
    final body = json.encode(log);
    final user = _userDataProvider;

    try {
      if (user != null && user.isLoggedIn) {
        final token = user.authenticationModel.accessToken;
        if (token == null || token.isEmpty) return false;

        final authHeaders = Map<String, String>.from(headers)..['Authorization'] = 'Bearer $token';
        offloadDataHeader = authHeaders;
        try {
          await _postLog(url, authHeaders, body);
          return true;
        } catch (exception) {
          if (!exception.toString().contains(ErrorConstants.INVALID_BEARER_TOKEN)) return false;
          if (!await user.silentLogin()) return false;

          final refreshedToken = user.authenticationModel.accessToken;
          if (refreshedToken == null || refreshedToken.isEmpty) return false;
          final refreshedHeaders = Map<String, String>.from(headers)..['Authorization'] = 'Bearer $refreshedToken';
          offloadDataHeader = refreshedHeaders;
          await _postLog(url, refreshedHeaders, body);
          return true;
        }
      }

      final tokenHeaders = Map<String, String>.from(headers);
      final gotToken = await _getToken(tokenHeaders);
      if (!gotToken || tokenHeaders['Authorization'] == null) return false;
      await _postLog(url, tokenHeaders, body);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _getToken(Map<String, String> requestHeaders) {
    final getNewToken = _getNewToken;
    return getNewToken?.call(requestHeaders) ?? NetworkHelper.getNewToken(requestHeaders);
  }

  Future<dynamic> _postLog(String url, Map<String, String>? requestHeaders, String body) {
    final authorizedPost = _authorizedPost;
    return authorizedPost?.call(url, requestHeaders, body) ?? NetworkHelper.authorizedPost(url, requestHeaders, body);
  }

  String? _resolveLoggerEndpoint() {
    final endpointProvider = _loggerEndpointProvider;
    final endpoint = endpointProvider != null
        ? endpointProvider()
        : (dotenv.isInitialized ? dotenv.maybeGet('MOBILE_APP_LOGGER') : null);
    if (endpoint == null || endpoint.trim().isEmpty) return null;
    return endpoint.trim();
  }

  void _resetProgress() {
    _timer.stop();
    _timer.reset();
    _percentDownloaded = 0.0;
    _percentUploaded = 0.0;
    _speedDownload = 0.0;
    _speedUpload = 0.0;
    _secondsElapsedDownload = 0;
    _secondsElapsedUpload = 0;
    cancelDownload();
    cancelUpload();
  }

  void _cancelActiveOperation() {
    _operationId++;
    cancelDownload();
    cancelUpload();
    _timer.stop();
  }

  SpeedTestRunning _runningState(SpeedTestPhase phase) => SpeedTestRunning(
    phase: phase,
    downloadProgress: _percentDownloaded,
    uploadProgress: _percentUploaded,
    currentSpeedMbps: phase == SpeedTestPhase.upload ? _speedUpload ?? 0.0 : _speedDownload ?? 0.0,
    secondsElapsed: phase == SpeedTestPhase.upload ? _secondsElapsedUpload : _secondsElapsedDownload,
  );

  bool _canContinue(int operationId) => !_disposed && operationId == _operationId && _state is SpeedTestRunning;

  bool _isCurrentPhase(int operationId, SpeedTestPhase phase) {
    if (!_canContinue(operationId)) return false;
    return (_state as SpeedTestRunning).phase == phase;
  }

  double _safeProgress(int bytesTransferred, int totalBytes) {
    if (totalBytes <= 0 || bytesTransferred < 0) return 0.0;
    final progress = bytesTransferred / totalBytes;
    if (!progress.isFinite) return 0.0;
    return progress.clamp(0.0, 1.0);
  }

  double _safeMbps(int bytesTransferred) {
    final elapsedSeconds = _timer.elapsedMicroseconds / 1000000.0;
    if (elapsedSeconds <= 0 || bytesTransferred <= 0) return 0.0;
    final speed = _convertToMbps(bytesTransferred / elapsedSeconds);
    return speed.isFinite ? speed : 0.0;
  }

  String _formatLogNumber(double value) => value.isFinite && value >= 0 ? value.toStringAsPrecision(3) : '0.00';

  String _describeError(Object exception) {
    final message = exception.toString();
    return message.startsWith('Exception: ') ? message.substring('Exception: '.length) : message;
  }

  double _convertToMbps(double bytesPerSecond) => bytesPerSecond / 125000;

  void _transition(SpeedTestState newState) {
    if (_disposed) return;
    _state = newState;
    notifyListeners();
  }

  set coordinates(Coordinates value) => _coordinates = value;
  set userDataProvider(UserDataProvider userDataProvider) => _userDataProvider = userDataProvider;
  set speed(double? lastSpeed) => _speedDownload = lastSpeed;

  SpeedTestState get state => _state;
  bool get isLoading => _isLoading;
  bool get isUCSDNetwork => _isUCSDWiFi;
  bool? get onSimulator => _onSimulator;
  bool get speedTestDone => _state is SpeedTestSuccess;
  String? get error => _error;
  int get timeElapsedDownload => _secondsElapsedDownload;
  int get timeElapsedUpload => _secondsElapsedUpload;
  double get percentDownloaded => _percentDownloaded;
  double get percentUploaded => _percentUploaded;
  double? get speed => _speedDownload;
  double? get uploadSpeed => _speedUpload;

  @override
  void dispose() {
    _disposed = true;
    _operationId++;
    cancelDownload();
    cancelUpload();
    _timer.stop();
    super.dispose();
  }
}
