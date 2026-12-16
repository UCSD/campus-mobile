import 'package:campus_mobile_experimental/core/models/classes.dart';
import 'package:campus_mobile_experimental/core/models/scheduled_class.dart';
import 'package:campus_mobile_experimental/ui/classes/class_calendar_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ScheduledClass _class(String course, String? time, {String type = 'LE'}) => ScheduledClass(
  course: ClassData(subjectCode: 'CSE', courseCode: course, courseTitle: 'Title $course'),
  section: SectionData(meetingType: type, time: time, days: 'MO'),
);

void main() {
  Future<List<ScheduledClass>> pump(WidgetTester tester, Map<String, List<ScheduledClass>> classes) async {
    final tapped = <ScheduledClass>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ClassCalendarView(enrolledClasses: classes, onClassTap: tapped.add, today: DateTime(2025, 12, 3)),
        ),
      ),
    );
    return tapped;
  }

  testWidgets('shows weekdays, class blocks, and untimed classes', (tester) async {
    final lecture = _class('110', '9:00 - 9:50');
    final online = _class('199', null);
    final tapped = await pump(tester, {
      'MO': [lecture],
      'TU': [],
      'WE': [],
      'TH': [],
      'FR': [],
      'SA': [],
      'SU': [],
      'OTHER': [online],
    });

    for (final day in ['Mon', 'Tue', 'Wed', 'Thu', 'Fri']) {
      expect(find.text(day), findsOneWidget);
    }
    expect(find.text('Sat'), findsNothing);
    expect(find.text('No set day or time'), findsOneWidget);
    expect(find.text('CSE 199'), findsOneWidget);

    await tester.tap(find.textContaining('CSE 110', findRichText: true));
    expect(tapped, [lecture]);
    await tester.ensureVisible(find.text('CSE 199'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CSE 199'));
    expect(tapped, [lecture, online]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows weekend columns only when there are weekend classes', (tester) async {
    await pump(tester, {
      'MO': [],
      'SA': [_class('8', '10:00 - 12:00')],
    });
    expect(find.text('Sat'), findsOneWidget);
    expect(find.text('Sun'), findsNothing);
  });

  testWidgets('overlapping classes sit side by side', (tester) async {
    await pump(tester, {
      'MO': [_class('110', '9:00 - 10:20'), _class('120', '9:30 - 10:50'), _class('130', '11:00 - 11:50')],
    });
    Rect rectOf(String course) => tester.getRect(
      find.ancestor(of: find.textContaining('CSE $course', findRichText: true), matching: find.byType(Material)).first,
    );
    final a = rectOf('110'), b = rectOf('120'), c = rectOf('130');
    expect(a.right, lessThanOrEqualTo(b.left));
    expect(a.width, closeTo(b.width, 0.01));
    expect(c.width, greaterThan(a.width * 1.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a very short class does not overflow', (tester) async {
    await pump(tester, {
      'MO': [_class('110', '9:00 - 9:10', type: 'Discussion section with a very long name')],
    });
    expect(tester.takeException(), isNull);
  });
}
