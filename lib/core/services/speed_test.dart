import 'dart:io';

import 'package:campus_mobile_experimental/app_networking.dart';
import 'package:campus_mobile_experimental/core/models/speed_test.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:wifi_connection/WifiConnection.dart';
import 'package:wifi_connection/WifiInfo.dart';

class SpeedTestService {
  SpeedTestService({
    Future<bool> Function()? simulatorCheck,
    Future<List<ConnectivityResult>> Function()? connectivityCheck,
    Future<WifiInfo?> Function()? wifiInfoReader,
    Future<bool> Function(Map<String, String> headers)? tokenFetcher,
    Future<dynamic> Function(String url, Map<String, String> headers)? jsonFetcher,
    String? downloadEndpoint,
    String? uploadEndpoint,
  }) : _simulatorCheck = simulatorCheck,
       _connectivityCheck = connectivityCheck,
       _wifiInfoReader = wifiInfoReader,
       _tokenFetcher = tokenFetcher,
       _jsonFetcher = jsonFetcher,
       _downloadEndpoint = downloadEndpoint,
       _uploadEndpoint = uploadEndpoint;

  final Future<bool> Function()? _simulatorCheck;
  final Future<List<ConnectivityResult>> Function()? _connectivityCheck;
  final Future<WifiInfo?> Function()? _wifiInfoReader;
  final Future<bool> Function(Map<String, String> headers)? _tokenFetcher;
  final Future<dynamic> Function(String url, Map<String, String> headers)? _jsonFetcher;
  final String? _downloadEndpoint;
  final String? _uploadEndpoint;

  final DeviceInfoPlugin _deviceInfo = DeviceInfoPlugin();
  final Connectivity _connectivity = Connectivity();
  final Map<String, String> headers = {'accept': 'application/json'};

  bool _isLoading = false;
  String? _error;
  SpeedTestModel? _speedTestModel;

  Future<bool> checkSimulation() async {
    final simulatorCheck = _simulatorCheck;
    if (simulatorCheck != null) return simulatorCheck();

    try {
      if (Platform.isAndroid) {
        final AndroidDeviceInfo androidInfo = await _deviceInfo.androidInfo;
        return !androidInfo.isPhysicalDevice;
      }
      if (Platform.isIOS) {
        final IosDeviceInfo iosInfo = await _deviceInfo.iosInfo;
        return !iosInfo.isPhysicalDevice;
      }
    } catch (_) {
      // Device metadata is optional; an unknown device should not block the card.
    }
    return false;
  }

  Future<bool> fetchSignedUrls() async {
    _error = null;
    _isLoading = true;
    try {
      final wifiInfo = await _readNetworkDiagnostics();
      if (wifiInfo == null) {
        _speedTestModel = SpeedTestModel.fromJson(null, null, null, false);
        return true;
      }

      final requestHeaders = Map<String, String>.from(headers);
      final tokenFetcher = _tokenFetcher;
      final gotToken = await (tokenFetcher?.call(requestHeaders) ?? NetworkHelper.getNewToken(requestHeaders));
      if (!gotToken) throw Exception('Unable to authenticate the speed test request.');

      final downloadEndpoint = _readEndpoint(_downloadEndpoint, 'SPEED_TEST_DOWNLOAD_ENDPOINT');
      final uploadEndpoint = _readEndpoint(_uploadEndpoint, 'SPEED_TEST_UPLOAD_ENDPOINT');
      if (downloadEndpoint.isEmpty || uploadEndpoint.isEmpty) {
        throw Exception('Speed test endpoints are not configured.');
      }

      final jsonFetcher = _jsonFetcher;
      final downloadResponse =
          await (jsonFetcher?.call(downloadEndpoint, requestHeaders) ??
              NetworkHelper.authorizedFetch(downloadEndpoint, requestHeaders));
      final uploadResponse =
          await (jsonFetcher?.call(uploadEndpoint, requestHeaders) ??
              NetworkHelper.authorizedFetch(uploadEndpoint, requestHeaders));

      final model = speedTestModelFromJson(wifiInfo, downloadResponse, uploadResponse, true);
      if (!model.canRunSpeedTest) {
        throw const FormatException('Speed test configuration did not include valid signed URLs.');
      }
      _speedTestModel = model;
      return true;
    } catch (exception) {
      _speedTestModel = SpeedTestModel.fromJson(null, null, null, false);
      _error = _describeError(exception);
      return false;
    } finally {
      _isLoading = false;
    }
  }

  Future<WifiInfo?> fetchNetworkDiagnostics() async {
    _isLoading = true;
    try {
      return await _readNetworkDiagnostics();
    } finally {
      _isLoading = false;
    }
  }

  Future<WifiInfo?> _readNetworkDiagnostics() async {
    final connectivityCheck = _connectivityCheck;
    final connectivity = await (connectivityCheck?.call() ?? _connectivity.checkConnectivity());
    if (!connectivity.contains(ConnectivityResult.wifi)) return null;

    final wifiInfoReader = _wifiInfoReader;
    return await (wifiInfoReader?.call() ?? WifiConnection.wifiInfo);
  }

  String _readEndpoint(String? override, String envKey) {
    if (override != null) return override.trim();
    if (!dotenv.isInitialized) return '';
    return (dotenv.maybeGet(envKey) ?? '').trim();
  }

  String _describeError(Object exception) {
    final message = exception.toString();
    return message.startsWith('Exception: ') ? message.substring('Exception: '.length) : message;
  }

  bool get isLoading => _isLoading;
  String? get error => _error;
  SpeedTestModel? get speedTestModel => _speedTestModel;
}
