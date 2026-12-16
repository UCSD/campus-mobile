import 'package:campus_mobile_experimental/core/models/scheduled_class.dart';

/// Builds an iCalendar (.ics) file from a student's class schedule so it can
/// be imported into Apple Calendar, Google Calendar, Outlook, etc.
///
/// The class schedule API has no term start or end date, so weekly classes
/// repeat from the Monday of the week containing [now] until the day before
/// the first final exam. With no finals, they repeat for [fallbackWeeks]
/// weeks. Midterms and finals have their own dates and are added once each.
/// All times are in San Diego time (America/Los_Angeles).
class ClassScheduleIcs {
  static const fallbackWeeks = 10;
  static const _timeZone = 'America/Los_Angeles';
  static const _dayCodes = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

  /// Returns the .ics text, or null if no section has a usable day and time.
  static String? build(List<ScheduledClass> sections, {String? termName, DateTime? now}) {
    now ??= DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final termStart = _addDays(today, 1 - today.weekday);

    final finalDates = [
      for (final s in sections)
        if (s.section.specialMtgCode == 'FI') parseDate(s.section.date),
    ].whereType<DateTime>().toList()..sort();
    final termEnd = finalDates.isNotEmpty ? _addDays(finalDates.first, -1) : _addDays(termStart, fallbackWeeks * 7 - 1);

    final stamp = _utcStamp(now.toUtc());
    final events = <String>[];
    final seen = <String>{};
    for (final scheduledClass in sections) {
      final event = _event(scheduledClass, termStart, termEnd, stamp);
      if (event == null) continue;
      // The provider lists a section once per meeting day; keep one copy.
      if (seen.add(event.uid)) events.add(event.text);
    }
    if (events.isEmpty) return null;

    final lines = [
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//UC San Diego//Campus Mobile//EN',
      'CALSCALE:GREGORIAN',
      'METHOD:PUBLISH',
      'X-WR-CALNAME:${_escape(termName == null ? 'UC San Diego Classes' : 'Classes – $termName')}',
      'X-WR-TIMEZONE:$_timeZone',
      ..._vTimeZone,
      ...events,
      'END:VCALENDAR',
    ];
    return lines.map(_fold).join('\r\n') + '\r\n';
  }

  static ({String uid, String text})? _event(
    ScheduledClass scheduledClass,
    DateTime termStart,
    DateTime termEnd,
    String stamp,
  ) {
    final section = scheduledClass.section;
    final times = parseTimeRange(section.time);
    if (times == null) return null;

    final code = section.specialMtgCode?.trim() ?? '';
    final isExam = code == 'MI' || code == 'FI';
    final days = parseDays(section.days);

    DateTime firstDay;
    String? rule;
    if (isExam) {
      final date = parseDate(section.date);
      if (date == null) return null;
      firstDay = date;
    } else {
      if (days.isEmpty) return null;
      final first = _firstMatchingDay(termStart, days);
      if (first.isAfter(termEnd)) return null;
      firstDay = first;
      // UNTIL must be in UTC; 07:59:59Z the next day is 23:59:59 Pacific (or
      // 22:59:59 in winter), so the last day's evening classes are included.
      final until = _addDays(termEnd, 1);
      rule = 'RRULE:FREQ=WEEKLY;BYDAY=${days.join(',')};UNTIL=${_date(until)}T075959Z';
    }

    final course = '${scheduledClass.subjectCode ?? ''} ${scheduledClass.courseCode ?? ''}'.trim();
    final type = section.meetingType?.trim() ?? '';
    final label = code == 'MI'
        ? 'Midterm'
        : code == 'FI'
        ? 'Final'
        : (type.isEmpty || type.toLowerCase() == 'unknown' ? '' : type);
    final summary = [course, label].where((s) => s.isNotEmpty).join(' ');
    final location = [section.building?.trim(), section.room?.trim()].where((s) => s != null && s.isNotEmpty).join(' ');
    final description = [
      scheduledClass.courseTitle,
      if ((section.instructorName ?? '').trim().isNotEmpty) 'Instructor: ${section.instructorName!.trim()}',
      if ((section.sectionCode ?? '').trim().isNotEmpty) 'Section: ${section.sectionCode!.trim()}',
    ].whereType<String>().join('\n');

    final uid = [
      scheduledClass.course.termCode,
      course,
      section.sectionCode ?? section.section,
      code.isEmpty ? type : code,
      section.date ?? section.days,
      section.time,
    ].map((part) => (part ?? '').replaceAll(RegExp(r'[^A-Za-z0-9]'), '')).join('-');

    final lines = [
      'BEGIN:VEVENT',
      'UID:$uid@campus-mobile.ucsd.edu',
      'DTSTAMP:$stamp',
      'DTSTART;TZID=$_timeZone:${_date(firstDay)}T${times.start}',
      'DTEND;TZID=$_timeZone:${_date(firstDay)}T${times.end}',
      if (rule != null) rule,
      'SUMMARY:${_escape(summary.isEmpty ? 'Class' : summary)}',
      if (location.isNotEmpty) 'LOCATION:${_escape(location)}',
      if (description.isNotEmpty) 'DESCRIPTION:${_escape(description)}',
      'END:VEVENT',
    ];
    return (uid: uid, text: lines.join('\r\n'));
  }

  /// "MOWEFR" -> ["MO", "WE", "FR"], in week order.
  static List<String> parseDays(String? days) {
    final found = RegExp(r'MO|TU|WE|TH|FR|SA|SU').allMatches(days ?? '').map((m) => m.group(0)!).toSet();
    return _dayCodes.where(found.contains).toList();
  }

  /// "9:00 - 10:20" (24 hour) -> start "090000", end "102000".
  static ({String start, String end})? parseTimeRange(String? time) {
    final minutes = parseMinutes(time);
    if (minutes == null) return null;
    String fmt(int m) => '${_two(m ~/ 60)}${_two(m % 60)}00';
    return (start: fmt(minutes.start), end: fmt(minutes.end));
  }

  /// "9:00 - 10:20" (24 hour) -> minutes after midnight, (540, 620).
  static ({int start, int end})? parseMinutes(String? time) {
    final matches = RegExp(r'(\d{1,2}):(\d{2})').allMatches(time ?? '').toList();
    if (matches.length < 2) return null;
    int toMinutes(RegExpMatch m) => int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
    final start = toMinutes(matches[0]), end = toMinutes(matches[1]);
    if (start >= 24 * 60 || end > 24 * 60 || end <= start) return null;
    return (start: start, end: end);
  }

  /// "2026-12-07" -> DateTime(2026, 12, 7), or null if it is not a date.
  static DateTime? parseDate(String? date) {
    final m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(date?.trim() ?? '');
    if (m == null) return null;
    return DateTime(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
  }

  static DateTime _firstMatchingDay(DateTime from, List<String> days) {
    for (var i = 0; i < 7; i++) {
      final day = _addDays(from, i);
      if (days.contains(_dayCodes[day.weekday - 1])) return day;
    }
    return from;
  }

  /// Adds calendar days (not 24 hour periods, which drift across DST changes).
  static DateTime _addDays(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);

  static String _two(int n) => n.toString().padLeft(2, '0');
  static String _date(DateTime d) => '${d.year.toString().padLeft(4, '0')}${_two(d.month)}${_two(d.day)}';
  static String _utcStamp(DateTime d) => '${_date(d)}T${_two(d.hour)}${_two(d.minute)}${_two(d.second)}Z';

  /// Escapes text values (RFC 5545 section 3.3.11).
  static String _escape(String text) => text
      .replaceAll('\\', '\\\\')
      .replaceAll(';', '\\;')
      .replaceAll(',', '\\,')
      .replaceAll(RegExp(r'\r\n|\r|\n'), '\\n');

  /// Folds lines longer than 75 bytes (RFC 5545 section 3.1). Splits between
  /// characters, never inside a multi-byte one.
  static String _fold(String line) {
    final out = StringBuffer();
    var bytes = 0;
    for (final rune in line.runes) {
      final char = String.fromCharCode(rune);
      final size = rune < 0x80 ? 1 : (rune < 0x800 ? 2 : (rune < 0x10000 ? 3 : 4));
      if (bytes + size > 75) {
        out.write('\r\n ');
        bytes = 1;
      }
      out.write(char);
      bytes += size;
    }
    return out.toString();
  }

  static const _vTimeZone = [
    'BEGIN:VTIMEZONE',
    'TZID:$_timeZone',
    'BEGIN:DAYLIGHT',
    'TZOFFSETFROM:-0800',
    'TZOFFSETTO:-0700',
    'TZNAME:PDT',
    'DTSTART:19700308T020000',
    'RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=2SU',
    'END:DAYLIGHT',
    'BEGIN:STANDARD',
    'TZOFFSETFROM:-0700',
    'TZOFFSETTO:-0800',
    'TZNAME:PST',
    'DTSTART:19701101T020000',
    'RRULE:FREQ=YEARLY;BYMONTH=11;BYDAY=1SU',
    'END:STANDARD',
    'END:VTIMEZONE',
  ];
}
