import 'dart:math';

import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/models/scheduled_class.dart';
import 'package:campus_mobile_experimental/core/utils/class_schedule_ics.dart';
import 'package:flutter/material.dart';

/// Weekly calendar of the student's classes: one column per day, one row per
/// hour, and a block for each class meeting. Classes without a set day or
/// time are listed underneath.
class ClassCalendarView extends StatelessWidget {
  const ClassCalendarView({super.key, required this.enrolledClasses, required this.onClassTap, this.today});

  /// Classes by weekday code ('MO' ... 'SU', plus 'OTHER'), as the provider
  /// stores them.
  final Map<String, List<ScheduledClass>> enrolledClasses;
  final void Function(ScheduledClass) onClassTap;

  /// Highlights today's column; defaults to now.
  final DateTime? today;

  static const hourHeight = 60.0;
  static const _gutterWidth = 44.0;
  static const _weekdays = ['MO', 'TU', 'WE', 'TH', 'FR'];
  static const _weekend = ['SA', 'SU'];
  static const _labels = {'MO': 'Mon', 'TU': 'Tue', 'WE': 'Wed', 'TH': 'Thu', 'FR': 'Fri', 'SA': 'Sat', 'SU': 'Sun'};
  static const _codes = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

  static const _palette = [
    Color(0xFF00629B), // UCSD blue
    Color(0xFFC69214), // gold
    Color(0xFF6E963B),
    Color(0xFFD462AD),
    Color(0xFF006A96),
    Color(0xFFFC8900),
    Color(0xFF8C55A3),
    Color(0xFF00897B),
  ];

  @override
  Widget build(BuildContext context) {
    final timed = <String, List<_Meeting>>{};
    final untimed = <ScheduledClass>[];
    final courses = <String>[];

    for (final entry in enrolledClasses.entries) {
      if (!_codes.contains(entry.key)) {
        untimed.addAll(entry.value);
        continue;
      }
      for (final scheduledClass in entry.value) {
        final course = _courseName(scheduledClass);
        if (!courses.contains(course)) courses.add(course);
        final minutes = ClassScheduleIcs.parseMinutes(scheduledClass.section.time);
        if (minutes == null) {
          if (!untimed.contains(scheduledClass)) untimed.add(scheduledClass);
        } else {
          (timed[entry.key] ??= []).add(_Meeting(scheduledClass, minutes.start, minutes.end));
        }
      }
    }

    timed.values.forEach(_DayColumn.layOut);

    final days = [..._weekdays, ..._weekend.where((d) => timed[d]?.isNotEmpty ?? false)];
    final all = timed.values.expand((m) => m).toList();
    final firstHour = all.isEmpty ? 8 : min(8, all.map((m) => m.start).reduce(min) ~/ 60);
    final lastHour = all.isEmpty ? 18 : max(18, (all.map((m) => m.end).reduce(max) + 59) ~/ 60);
    final todayCode = _codes[(today ?? DateTime.now()).weekday - 1];

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lineColor = Theme.of(context).dividerColor.withValues(alpha: 0.4);
    final labelStyle = (isDark ? descriptiveTextSmallDark : descriptiveTextSmallLight).copyWith(fontSize: 11);
    Color colorFor(ScheduledClass c) => _palette[courses.indexOf(_courseName(c)) % _palette.length];

    return Column(
      children: [
        // Day headers
        Padding(
          padding: const EdgeInsets.only(left: _gutterWidth),
          child: Row(
            children: [
              for (final day in days)
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: day == todayCode ? Theme.of(context).colorScheme.secondary : lineColor,
                          width: day == todayCode ? 2 : 1,
                        ),
                      ),
                    ),
                    child: Text(
                      _labels[day]!,
                      style: labelStyle.copyWith(
                        fontSize: 13,
                        fontWeight: day == todayCode ? FontWeight.bold : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: (lastHour - firstHour) * hourHeight + 8,
                  child: Stack(
                    children: [
                      // Hour lines and labels
                      for (var hour = firstHour; hour <= lastHour; hour++)
                        Positioned(
                          top: (hour - firstHour) * hourHeight,
                          left: 0,
                          right: 0,
                          child: Row(
                            children: [
                              SizedBox(
                                width: _gutterWidth,
                                child: Transform.translate(
                                  offset: const Offset(0, -7),
                                  child: Text(_hourLabel(hour), textAlign: TextAlign.center, style: labelStyle),
                                ),
                              ),
                              Expanded(child: Container(height: 1, color: lineColor)),
                            ],
                          ),
                        ),
                      // Class blocks
                      Positioned.fill(
                        left: _gutterWidth,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final day in days)
                              Expanded(
                                child: _DayColumn(
                                  meetings: timed[day] ?? <_Meeting>[],
                                  firstHour: firstHour,
                                  isToday: day == todayCode,
                                  lineColor: lineColor,
                                  colorFor: colorFor,
                                  onTap: onClassTap,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (untimed.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 16, 12, 4),
                    child: Text('No set day or time', style: labelStyle.copyWith(fontSize: 14)),
                  ),
                  for (final scheduledClass in untimed)
                    ListTile(
                      dense: true,
                      leading: CircleAvatar(radius: 6, backgroundColor: colorFor(scheduledClass)),
                      title: Text(_courseName(scheduledClass)),
                      subtitle: Text(scheduledClass.courseTitle ?? ''),
                      onTap: () => onClassTap(scheduledClass),
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  static String _courseName(ScheduledClass c) => '${c.subjectCode ?? ''} ${c.courseCode ?? ''}'.trim();

  static String _hourLabel(int hour) {
    final h = hour % 12 == 0 ? 12 : hour % 12;
    return '$h ${hour < 12 || hour == 24 ? 'AM' : 'PM'}';
  }
}

class _Meeting {
  _Meeting(this.scheduledClass, this.start, this.end);

  final ScheduledClass scheduledClass;
  final int start, end;

  /// Position among overlapping meetings, and how many share that space
  int column = 0, columns = 1;
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({
    required this.meetings,
    required this.firstHour,
    required this.isToday,
    required this.lineColor,
    required this.colorFor,
    required this.onTap,
  });

  final List<_Meeting> meetings;
  final int firstHour;
  final bool isToday;
  final Color lineColor;
  final Color Function(ScheduledClass) colorFor;
  final void Function(ScheduledClass) onTap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      return Container(
        decoration: BoxDecoration(
          color: isToday ? Theme.of(context).colorScheme.secondary.withValues(alpha: 0.06) : null,
          border: Border(left: BorderSide(color: lineColor)),
        ),
        child: Stack(
          children: [
            for (final m in meetings)
              Positioned(
                top: (m.start - firstHour * 60) / 60 * ClassCalendarView.hourHeight,
                height: max(18, (m.end - m.start) / 60 * ClassCalendarView.hourHeight - 2),
                left: width / m.columns * m.column + 1,
                width: width / m.columns - 2,
                child: _ClassBlock(meeting: m, color: colorFor(m.scheduledClass), onTap: onTap),
              ),
          ],
        ),
      );
    },
  );

  /// Splits the column width between meetings that overlap in time.
  static void layOut(List<_Meeting> meetings) {
    meetings.sort((a, b) => a.start != b.start ? a.start - b.start : b.end - a.end);
    var group = <_Meeting>[];
    var groupEnd = -1;

    void finish() {
      final columns = group.isEmpty ? 1 : group.map((m) => m.column).reduce(max) + 1;
      for (final m in group) m.columns = columns;
    }

    for (final m in meetings) {
      if (m.start >= groupEnd) {
        finish();
        group = [];
      }
      final taken = group.where((o) => o.end > m.start).map((o) => o.column).toSet();
      var column = 0;
      while (taken.contains(column)) column++;
      m.column = column;
      group.add(m);
      groupEnd = max(groupEnd, m.end);
    }
    finish();
  }
}

class _ClassBlock extends StatelessWidget {
  const _ClassBlock({required this.meeting, required this.color, required this.onTap});

  final _Meeting meeting;
  final Color color;
  final void Function(ScheduledClass) onTap;

  @override
  Widget build(BuildContext context) {
    final c = meeting.scheduledClass;
    final type = c.section.meetingType?.trim() ?? '';
    final course = ClassCalendarView._courseName(c);
    return Semantics(
      button: true,
      label: '$course ${type.toLowerCase() == 'unknown' ? '' : type}',
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(4),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onTap(c),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(3, 2, 2, 2),
            // One Text (not a Column) so very short blocks clip instead of overflowing
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: course,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                  if (type.isNotEmpty && type.toLowerCase() != 'unknown')
                    TextSpan(text: '\n$type', style: const TextStyle(fontSize: 10)),
                ],
              ),
              style: const TextStyle(color: Colors.white, height: 1.15),
              overflow: TextOverflow.clip,
            ),
          ),
        ),
      ),
    );
  }
}
