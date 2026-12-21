import 'dart:convert';

import 'package:barcode_widget/barcode_widget.dart';
import 'package:campus_mobile_experimental/core/models/scheduled_class.dart';
import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';

/// Pushes Student ID and Classes data to the native home screen widgets
/// (ios/CampusWidgets, android/app/src/main/kotlin/edu/ucsd/HomeWidgets.kt).
class HomeWidgetService {
  static const appGroupId = 'group.edu.ucsd.ucsandiego';
  static const _days = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];
  static const barcodeSize = Size(300, 80);
  static Future<void>? _lastOperation;

  /// Widget writes and logout clears are async, so serialize them to keep a
  /// stale refresh from overwriting cleared data.
  static Future<void> _runExclusive(Future<void> Function() action) =>
      _lastOperation = (_lastOperation ?? Future<void>.value()).then((_) => action()).catchError((_) {});

  static Future<void> syncStudentId(String name, String major, String barcode, String tsn) => _runExclusive(() async {
    await HomeWidget.saveWidgetData<String>('student_name', name.isEmpty ? null : name);
    await HomeWidget.saveWidgetData<String>('student_major', major.isEmpty ? null : major);
    await HomeWidget.saveWidgetData<String>('student_tsn', tsn.isEmpty ? null : tsn);
    if (barcode.isEmpty) {
      await HomeWidget.saveWidgetData<String>('student_barcode', null);
    } else {
      // Neither iOS nor Android draws Codabar natively, so reuse barcode_widget as a PNG.
      await HomeWidget.renderFlutterWidget(barcodeImage(barcode), key: 'student_barcode', logicalSize: barcodeSize);
    }
    await HomeWidget.updateWidget(name: 'StudentIdWidget');
    await HomeWidget.updateWidget(name: 'ClassesWidget'); // shows the name and major too
  });

  /// Sized explicitly: renderFlutterWidget wraps this in a Column, where BarcodeWidget
  /// would default to width / 2 (150px) tall and overflow the 80px image.
  static Widget barcodeImage(String barcode) => BarcodeWidget(
    barcode: Barcode.codabar(),
    data: barcode,
    width: barcodeSize.width,
    height: barcodeSize.height,
    drawText: false,
    backgroundColor: Colors.white,
  );

  /// One list per weekday so the widget picks "today" itself after midnight.
  static Future<void> syncClasses(Map<String, List<ScheduledClass>> classesByDay) => _runExclusive(() async {
    for (final day in _days) {
      final classes = (classesByDay[day] ?? []).map(classData).toList();
      await HomeWidget.saveWidgetData<String>('classes_$day', jsonEncode(classes));
    }
    await HomeWidget.updateWidget(name: 'ClassesWidget');
  });

  /// Native widgets need the actual start time to select classes and count down.
  static Map<String, Object?> classData(ScheduledClass c) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(c.section.time?.split('-').first.trim() ?? '');
    final hour = match == null ? null : int.parse(match[1]!);
    final minute = match == null ? null : int.parse(match[2]!);
    final course = [
      c.subjectCode,
      c.courseCode,
    ].whereType<String>().map((field) => field.trim()).where((field) => field.isNotEmpty).join(' ');
    final building = c.section.building?.trim() ?? '';
    final room = c.section.room?.trim() ?? '';
    final location = room == building || room.startsWith('$building ')
        ? room
        : [building, room].where((field) => field.isNotEmpty).join(' ');
    return {
      'title': course.isEmpty ? 'Class' : course,
      'location': location,
      'startMinutes': hour != null && minute != null && hour < 24 && minute < 60 ? hour * 60 + minute : null,
    };
  }

  /// Logout: the widgets must never keep showing the previous user's ID.
  static Future<void> clear() => _runExclusive(() async {
    for (final key in [
      'student_name',
      'student_major',
      'student_barcode',
      'student_tsn',
      for (final day in _days) 'classes_$day',
    ]) {
      await HomeWidget.saveWidgetData<String>(key, null);
    }
    await HomeWidget.updateWidget(name: 'StudentIdWidget');
    await HomeWidget.updateWidget(name: 'ClassesWidget');
  });
}
