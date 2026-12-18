/// ============================================================================
/// File: esrimap_fixture_recorder.dart
/// Description: Debug-only recorder that captures solved walking routes and the
///              raw ArcGIS location events received while following them, as
///              JSON for anonymization and replay fixtures (MA-708 Phase 0).
/// ============================================================================

import 'dart:convert';
import 'dart:io';

import 'package:arcgis_maps/arcgis_maps.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Records one solved route plus the location events that follow it.
///
/// Every entry point returns immediately unless [kDebugMode] is true, so
/// release builds neither record nor write files. Times are stored only as
/// millisecond offsets from the start of the recording; no wall-clock time,
/// tokens, or device identifiers are written.
class EsriMapFixtureRecorder {
  /// Upper bound on fixes kept per recording (about one hour at 1 Hz).
  static const int MAX_FIXES = 3600;

  /// Number of recording files kept on the device; older files are deleted.
  static const int MAX_FILES = 10;

  /// Rewrite the current file after this many new fixes.
  static const int WRITE_EVERY_FIXES = 30;

  /// File name prefix inside the application documents directory.
  static const String FILE_PREFIX = 'esrimap_fixture_';

  static Map<String, dynamic>? _route;
  static final List<Map<String, dynamic>> _fixes = [];
  static DateTime? _startedAt;

  /// Starts a new recording for a solved [route], writing the previous one first.
  static Future<void> recordRoute(ArcGISRoute route, {required String travelMode}) async {
    if (!kDebugMode) return;
    await flush();
    startRecording({
      'travelMode': travelMode,
      'totalLengthMeters': _finite(route.totalLength),
      'totalTimeMinutes': _finite(route.totalTime),
      'travelTimeMinutes': _finite(route.travelTime),
      'routeGeometry': route.routeGeometry?.toJson(),
      'stops': [
        for (final stop in route.stops) {'name': stop.name, 'geometry': stop.geometry?.toJson()},
      ],
      'maneuvers': [
        for (final m in route.directionManeuvers)
          {
            'text': m.directionText,
            'type': m.maneuverType.name,
            'lengthMeters': _finite(m.length),
            'durationMinutes': _finite(m.duration),
            'fromLevel': m.fromLevel,
            'toLevel': m.toLevel,
            'geometry': m.geometry?.toJson(),
          },
      ],
    });
    await flush();
  }

  /// Adds one raw [location] event to the current recording.
  static void recordLocation(ArcGISLocation location) {
    if (!kDebugMode) return;
    final position = location.position;
    addFix(
      x: position.x,
      y: position.y,
      wkid: position.spatialReference?.wkid,
      timestamp: location.timestamp,
      receivedAt: DateTime.now(),
      horizontalAccuracy: location.horizontalAccuracy,
      verticalAccuracy: location.verticalAccuracy,
      speed: location.speed,
      course: location.course,
      lastKnown: location.lastKnown,
    );
    final isWriteDue = _fixes.isNotEmpty && _fixes.length % WRITE_EVERY_FIXES == 0;
    if (isWriteDue) flush();
  }

  /// Begins a recording from an already-serialized [route] map.
  @visibleForTesting
  static void startRecording(Map<String, dynamic> route, {DateTime? now}) {
    if (!kDebugMode) return;
    _route = route;
    _fixes.clear();
    _startedAt = now ?? DateTime.now();
  }

  /// Adds one fix from plain values; ignored when no route is being recorded.
  @visibleForTesting
  static void addFix({
    required double x,
    required double y,
    int? wkid,
    DateTime? timestamp,
    required DateTime receivedAt,
    required double horizontalAccuracy,
    required double verticalAccuracy,
    required double speed,
    required double course,
    required bool lastKnown,
  }) {
    if (!kDebugMode) return;
    final startedAt = _startedAt;
    final isNotRecording = _route == null || startedAt == null;
    if (isNotRecording || _fixes.length >= MAX_FIXES) return;
    _fixes.add({
      'x': _finite(x),
      'y': _finite(y),
      'wkid': wkid,
      'sampleOffsetMs': timestamp?.difference(startedAt).inMilliseconds,
      'receivedOffsetMs': receivedAt.difference(startedAt).inMilliseconds,
      'horizontalAccuracyMeters': _finite(horizontalAccuracy),
      'verticalAccuracyMeters': _finite(verticalAccuracy),
      'speedMetersPerSecond': _finite(speed),
      'courseDegrees': _finite(course),
      'lastKnown': lastKnown,
    });
  }

  /// Returns the current recording as JSON, or null when nothing is recorded.
  @visibleForTesting
  static String? encodeRecording() {
    final route = _route;
    if (route == null) return null;
    return jsonEncode({'formatVersion': 1, 'route': route, 'fixes': _fixes});
  }

  /// Writes the current recording to its file and prunes old recordings.
  static Future<void> flush() async {
    if (!kDebugMode) return;
    final json = encodeRecording();
    final startedAt = _startedAt;
    if (json == null || startedAt == null) return;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$FILE_PREFIX${startedAt.millisecondsSinceEpoch}.json');
      await file.writeAsString(json);
      final recordings =
          dir.listSync().whereType<File>().where((f) => f.uri.pathSegments.last.startsWith(FILE_PREFIX)).toList()
            ..sort((a, b) => a.path.compareTo(b.path));
      for (final old in recordings.take(recordings.length - MAX_FILES)) {
        await old.delete();
      }
      debugPrint('Esri fixture recorder: ${_fixes.length} fixes -> ${file.path}');
    } catch (e) {
      debugPrint('Esri fixture recorder write failed: $e');
    }
  }

  /// JSON cannot encode NaN or infinity, which the SDK uses for unknown values.
  static double? _finite(double value) => value.isFinite ? value : null;
}
