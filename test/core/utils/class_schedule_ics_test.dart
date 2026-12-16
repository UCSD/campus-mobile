import 'package:campus_mobile_experimental/core/models/classes.dart';
import 'package:campus_mobile_experimental/core/models/scheduled_class.dart';
import 'package:campus_mobile_experimental/core/utils/class_schedule_ics.dart';
import 'package:flutter_test/flutter_test.dart';

ScheduledClass _section({
  String subject = 'CSE',
  String course = '110',
  String? days = 'MOWEFR',
  String? time = '9:00 - 9:50',
  String? type = 'LE',
  String? code,
  String? date,
  String? building = 'CENTR',
  String? room = '115',
}) => ScheduledClass(
  course: ClassData(termCode: 'FA26', subjectCode: subject, courseCode: course, courseTitle: 'Software Engineering'),
  section: SectionData(
    sectionCode: 'A00',
    meetingType: type,
    days: days,
    time: time,
    specialMtgCode: code,
    date: date,
    building: building,
    room: room,
    instructorName: 'Doe, Jane',
  ),
);

/// Unfolds lines and splits the file into its VEVENT blocks.
List<String> _events(String ics) {
  final unfolded = ics.replaceAll('\r\n ', '');
  return RegExp(r'BEGIN:VEVENT\r\n(.*?)END:VEVENT', dotAll: true).allMatches(unfolded).map((m) => m.group(1)!).toList();
}

void main() {
  // Wednesday, December 3 2025
  final now = DateTime(2025, 12, 3, 10);

  test('weekly class repeats from this Monday until the day before the first final', () {
    final ics = ClassScheduleIcs.build(
      [_section(), _section(code: 'FI', type: 'FI', days: 'SA', time: '8:00 - 10:59', date: '2025-12-13')],
      termName: 'Fall Quarter 2025',
      now: now,
    )!;

    final events = _events(ics);
    expect(events, hasLength(2));
    expect(events[0], contains('DTSTART;TZID=America/Los_Angeles:20251201T090000'));
    expect(events[0], contains('DTEND;TZID=America/Los_Angeles:20251201T095000'));
    expect(events[0], contains('RRULE:FREQ=WEEKLY;BYDAY=MO,WE,FR;UNTIL=20251213T075959Z'));
    expect(events[0], contains('SUMMARY:CSE 110 LE'));
    expect(events[0], contains('LOCATION:CENTR 115'));
    expect(events[0], contains(r'DESCRIPTION:Software Engineering\nInstructor: Doe\, Jane\nSection: A00'));

    expect(events[1], contains('DTSTART;TZID=America/Los_Angeles:20251213T080000'));
    expect(events[1], contains('DTEND;TZID=America/Los_Angeles:20251213T105900'));
    expect(events[1], isNot(contains('RRULE')));
    expect(events[1], contains('SUMMARY:CSE 110 Final'));

    expect(ics, contains('X-WR-CALNAME:Classes – Fall Quarter 2025'));
    expect(ics, startsWith('BEGIN:VCALENDAR\r\n'));
    expect(ics, endsWith('END:VCALENDAR\r\n'));
    expect(ics, contains('BEGIN:VTIMEZONE'));
  });

  test('first occurrence is the first meeting day on or after Monday', () {
    final ics = ClassScheduleIcs.build([_section(days: 'TUTH', time: '14:00 - 15:20')], now: now)!;
    expect(_events(ics).single, contains('DTSTART;TZID=America/Los_Angeles:20251202T140000'));
  });

  test('without finals, classes repeat for the fallback number of weeks', () {
    final ics = ClassScheduleIcs.build([_section()], now: now)!;
    // Monday Dec 1 + 10 weeks - 1 day = Sunday Feb 8, so UNTIL is the next day
    expect(_events(ics).single, contains('UNTIL=20260209T075959Z'));
    expect(ics, contains('X-WR-CALNAME:UC San Diego Classes'));
  });

  test('a section listed under several days is exported once', () {
    final section = _section();
    final ics = ClassScheduleIcs.build([section, section, section], now: now)!;
    expect(_events(ics), hasLength(1));
  });

  test('midterms are single events on their date', () {
    final ics = ClassScheduleIcs.build([
      _section(code: 'MI', type: 'MI', days: 'TH', time: '19:00 - 20:50', date: '2025-10-23'),
    ], now: now)!;
    final event = _events(ics).single;
    expect(event, contains('DTSTART;TZID=America/Los_Angeles:20251023T190000'));
    expect(event, contains('SUMMARY:CSE 110 Midterm'));
    expect(event, isNot(contains('RRULE')));
  });

  test('sections without a usable day, time or date are skipped', () {
    expect(ClassScheduleIcs.build([_section(time: null)], now: now), isNull);
    expect(ClassScheduleIcs.build([_section(time: 'TBA')], now: now), isNull);
    expect(ClassScheduleIcs.build([_section(days: 'TBA')], now: now), isNull);
    expect(ClassScheduleIcs.build([_section(code: 'FI', date: null)], now: now), isNull);
    expect(ClassScheduleIcs.build([], now: now), isNull);
  });

  test('weekly classes are dropped when exported after the last week of classes', () {
    final ics = ClassScheduleIcs.build([
      _section(),
      _section(code: 'FI', days: 'MO', time: '8:00 - 10:59', date: '2025-12-01'),
    ], now: now)!;
    expect(_events(ics), hasLength(1));
    expect(_events(ics).single, contains('Final'));
  });

  test('long lines are folded to 75 bytes', () {
    final ics = ClassScheduleIcs.build([_section(building: 'A' * 200)], now: now)!;
    for (final line in ics.split('\r\n')) {
      expect(line.length, lessThanOrEqualTo(75));
    }
    expect(_events(ics).single, contains('LOCATION:${'A' * 200} 115'));
  });

  test('parses times and days', () {
    expect(ClassScheduleIcs.parseMinutes('9:00 - 10:20'), (start: 540, end: 620));
    expect(ClassScheduleIcs.parseMinutes('17:01-19:20'), (start: 1021, end: 1160));
    expect(ClassScheduleIcs.parseMinutes('10:00 - 9:00'), isNull);
    expect(ClassScheduleIcs.parseDays('FRMO'), ['MO', 'FR']);
  });
}
