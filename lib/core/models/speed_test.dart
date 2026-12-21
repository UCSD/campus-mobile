import 'dart:convert';
import 'dart:io';

import 'package:wifi_connection/WifiInfo.dart';

class SpeedTestModel {
  bool? isUCSDWifi;
  String? uploadUrl;
  String? downloadUrl;
  String? platform;
  String? ssid;
  String? bssid;
  String? ipAddress;
  String? macAddress;
  String? linkSpeed;
  String? signalStrength;
  String? frequency;
  String? networkID;
  String? isHiddenSSID;
  String? routerIP;
  String? channel;
  double? latitude;
  double? longitude;
  String? timeStamp;
  double? downloadSpeed;
  double? uploadSpeed;

  SpeedTestModel({
    this.isUCSDWifi,
    this.uploadUrl,
    this.downloadUrl,
    this.platform,
    this.ssid,
    this.bssid,
    this.ipAddress,
    this.macAddress,
    this.linkSpeed,
    this.signalStrength,
    this.frequency,
    this.networkID,
    this.isHiddenSSID,
    this.routerIP,
    this.channel,
    this.latitude,
    this.longitude,
    this.timeStamp,
    this.downloadSpeed,
    this.uploadSpeed,
  });

  bool get canRunSpeedTest =>
      isUCSDWifi == true &&
      downloadUrl != null &&
      downloadUrl!.isNotEmpty &&
      uploadUrl != null &&
      uploadUrl!.isNotEmpty;

  factory SpeedTestModel.fromJson(
    WifiInfo? wifiInfo,
    Map<String, dynamic>? downloadJson,
    Map<String, dynamic>? uploadJson,
    bool isUCSDWifi,
  ) {
    if (wifiInfo == null) return SpeedTestModel(isUCSDWifi: false);

    return SpeedTestModel(
      isUCSDWifi: isUCSDWifi,
      downloadUrl: _readSignedUrl(downloadJson),
      uploadUrl: _readSignedUrl(uploadJson),
      platform: Platform.isAndroid ? 'Android' : (Platform.isIOS ? 'iOS' : 'Unknown'),
      ssid: wifiInfo.ssid ?? '',
      bssid: wifiInfo.bssid ?? '',
      ipAddress: wifiInfo.ipAddress ?? '',
      macAddress: wifiInfo.macAddress ?? '',
      linkSpeed: wifiInfo.linkSpeed ?? '',
      signalStrength: wifiInfo.signalStrength ?? '',
      frequency: wifiInfo.frequency ?? '',
      networkID: wifiInfo.networkId ?? '',
      isHiddenSSID: wifiInfo.isHiddenSSID ?? '',
      routerIP: wifiInfo.routerIp ?? '',
      channel: wifiInfo.channel ?? '',
      latitude: 0.0,
      longitude: 0.0,
      timeStamp: DateTime.now().toString(),
      downloadSpeed: 0.0,
      uploadSpeed: 0.0,
    );
  }

  static String? _readSignedUrl(Map<String, dynamic>? json) {
    final value = json?['signed_url'];
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

SpeedTestModel speedTestModelFromJson(
  WifiInfo? wifiInfo,
  dynamic downloadResponse,
  dynamic uploadResponse,
  bool isUCSDWifi,
) => SpeedTestModel.fromJson(wifiInfo, _decodeJsonMap(downloadResponse), _decodeJsonMap(uploadResponse), isUCSDWifi);

Map<String, dynamic>? _decodeJsonMap(dynamic response) {
  if (response == null) return null;

  dynamic decoded = response;
  if (response is String) {
    if (response.trim().isEmpty) return null;
    decoded = json.decode(response);
  }

  if (decoded is Map<String, dynamic>) return decoded;
  if (decoded is Map) return Map<String, dynamic>.from(decoded);
  return null;
}
