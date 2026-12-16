import 'package:campus_mobile_experimental/core/models/scheduled_class.dart';
import 'package:campus_mobile_experimental/core/providers/classes.dart';
import 'package:campus_mobile_experimental/core/utils/class_schedule_ics.dart';
import 'package:campus_mobile_experimental/ui/classes/class_calendar_view.dart';
import 'package:campus_mobile_experimental/ui/classes/share_ics.dart';
import 'package:campus_mobile_experimental/ui/common/app_snack_bar.dart';
import 'package:campus_mobile_experimental/ui/common/container_view.dart';
import 'package:campus_mobile_experimental/ui/common/time_range_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_sticky_header/flutter_sticky_header.dart';
import 'package:provider/provider.dart';
import 'package:campus_mobile_experimental/app_styles.dart';

class ClassList extends StatefulWidget {
  @override
  State<ClassList> createState() => _ClassListState();
}

class _ClassListState extends State<ClassList> {
  bool _showCalendar = false;
  bool _exporting = false;

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<ClassScheduleDataProvider>(context);
    return ContainerView(
      child: Column(
        children: [
          _buildToolbar(context, provider),
          Expanded(
            child: _showCalendar
                ? ClassCalendarView(
                    enrolledClasses: provider.enrolledClasses,
                    onClassTap: (c) => _showClassDetails(context, c),
                  )
                : buildSchedule(context, provider),
          ),
        ],
      ),
    );
  }

  Widget _buildToolbar(BuildContext context, ClassScheduleDataProvider provider) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
    child: Row(
      children: [
        Expanded(
          child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('List'), icon: Icon(Icons.view_list)),
              ButtonSegment(value: true, label: Text('Calendar'), icon: Icon(Icons.calendar_view_week)),
            ],
            selected: {_showCalendar},
            showSelectedIcon: false,
            onSelectionChanged: (selection) => setState(() => _showCalendar = selection.first),
          ),
        ),
        Builder(
          // Its own context, so the iPad share popover points at this button
          builder: (buttonContext) => IconButton(
            tooltip: 'Download .ics to add classes to your calendar',
            icon: _exporting
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.file_download_outlined),
            onPressed: _exporting ? null : () => _exportIcs(buttonContext, provider),
          ),
        ),
      ],
    ),
  );

  Future<void> _exportIcs(BuildContext buttonContext, ClassScheduleDataProvider provider) async {
    final ics = ClassScheduleIcs.build(provider.allSections, termName: provider.termName);
    if (ics == null) {
      AppSnackBar.show(context, 'No scheduled classes to add to your calendar.');
      return;
    }
    final box = buttonContext.findRenderObject() as RenderBox?;
    setState(() => _exporting = true);
    try {
      await shareIcsFile(
        ics,
        fileName: 'ucsd-classes.ics',
        origin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      );
    } catch (e) {
      if (mounted) AppSnackBar.show(context, 'Could not export your calendar. Please try again.');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _showClassDetails(BuildContext context, ScheduledClass scheduledClass) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: _buildClassCard(
            sheetContext,
            scheduledClass,
            isMidterm: scheduledClass.section.specialMtgCode == 'MI',
          ),
        ),
      ),
    );
  }

  Widget buildSchedule(BuildContext context, ClassScheduleDataProvider provider) {
    // Copy rather than adding midterms to the provider's own map on every build
    final classesByDay = {...provider.enrolledClasses, ...provider.midterms}..remove('OTHER');
    final other = [...?provider.enrolledClasses['OTHER'], ...?provider.midterms['OTHER']];
    if (other.isNotEmpty) classesByDay['OTHER'] = other;

    List<Widget> list = [];
    classesByDay.forEach((key, classes) {
      if (classes.isEmpty) return;
      list.add(
        SliverStickyHeader(
          header: buildWeekDayHeader(context, key),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate((context, index) {
              if (key == 'MI') return buildMidterm(context, classes[index]);
              return buildClass(context, classes[index]);
            }, childCount: classes.length),
          ),
        ),
      );
    });
    return CustomScrollView(slivers: list);
  }

  //  Widget buildHeader(
  //      BuildContext context, String weekday, String specialMtgCode) {
  //    if (specialMtgCode == null) {
  //      buildWeekDayHeader(context, weekday);
  //    } else {
  //      return Container(
  //        color: Theme.of(context).secondaryHeaderColor,
  //        child: Padding(
  //          padding: const EdgeInsets.all(12.0),
  //          child: Text(
  //            "Midterm",
  //            style: TextStyle(
  //              fontSize: 20.0,
  //              color: Colors.white,
  //            ),
  //          ),
  //        ),
  //      );
  //    }
  //  }

  Widget buildWeekDayHeader(BuildContext context, String weekday) {
    weekday = abbrevToFullWeekday(weekday);
    return Container(
      color: Theme.of(context).brightness == Brightness.light ? lightPrimaryColor : descriptiveTextColorLight,
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Text(weekday, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.white)),
      ),
    );
  }

  Widget buildClass(BuildContext context, ScheduledClass? scheduledClass) => _buildClassCard(context, scheduledClass);

  String abbrevToFullWeekday(String? abbreviation) {
    switch (abbreviation) {
      case 'MO':
        return 'Monday';
      case 'TU':
        return 'Tuesday';
      case 'WE':
        return 'Wednesday';
      case 'TH':
        return 'Thursday';
      case 'FR':
        return 'Friday';
      case 'SA':
        return 'Saturday';
      case 'SU':
        return 'Sunday';
      case 'MI':
        return 'Midterms';
      default:
        return 'Other';
    }
  }

  Widget buildMidterm(BuildContext context, ScheduledClass? scheduledClass) =>
      _buildClassCard(context, scheduledClass, isMidterm: true);

  Widget _buildClassCard(BuildContext context, ScheduledClass? scheduledClass, {bool isMidterm = false}) {
    final sectionData = scheduledClass?.section;
    if (scheduledClass == null || sectionData == null) return Card();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleStyle = isDark ? titleSmallDark : titleSmallLight;
    final detailStyle = (isDark ? descriptiveTextSmallDark : descriptiveTextSmallLight).copyWith(fontSize: 16);
    final meetingType = sectionData.meetingType?.trim() ?? '';
    final meetingLabel = isMidterm
        ? '${abbrevToFullWeekday(sectionData.days)}, ${formatDate(sectionData.date) ?? 'TBD'}'
        : scheduledClass.displayDays;
    final meetingTypeLabel = meetingType.toLowerCase() == 'unknown' ? '' : meetingType;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Course Code and Meeting Type:
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    '${scheduledClass.subjectCode ?? ''} ${scheduledClass.courseCode ?? ''}'.trim(),
                    style: titleStyle,
                  ),
                ),
                if (meetingTypeLabel.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(meetingTypeLabel, textAlign: TextAlign.end, style: detailStyle),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 2),
            // Course Title:
            Text(scheduledClass.courseTitle ?? 'Course title unavailable', style: detailStyle),
            const SizedBox(height: 8),
            // Instructor:
            _detailRow(Icons.person_outline, 'Instructor: ${sectionData.instructorName}', detailStyle),
            // Meeting Time, Days, and Date:
            _detailRow(
              Icons.schedule_outlined,
              null,
              detailStyle,
              trailing: Wrap(
                spacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  sectionData.time == null ? Text('TBD', style: detailStyle) : TimeRangeWidget(time: sectionData.time!),
                  Text('· $meetingLabel', style: detailStyle),
                ],
              ),
            ),
            // Classroom Location:
            _detailRow(Icons.location_on_outlined, 'Location: ${_formatLocation(scheduledClass)}', detailStyle),
            // Evaluation Option:
            if (!isMidterm)
              _detailRow(Icons.check_box_outlined, 'Evaluation: ${scheduledClass.gradeOption}', detailStyle),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(IconData icon, String? text, TextStyle style, {Widget? trailing}) {
    final value = text?.trim() ?? '';
    final hasValue = value.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 17, color: style.color),
          const SizedBox(width: 7),
          Expanded(
            child: Wrap(
              spacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (hasValue) Text(value, style: style) else if (trailing == null) Text('TBD', style: style),
                if (trailing != null) trailing,
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatLocation(ScheduledClass scheduledClass) {
    final building = scheduledClass.section.building?.trim() ?? '';
    final room = scheduledClass.section.room?.trim() ?? '';
    if (room.isEmpty) return building.isEmpty ? 'TBD' : building;
    if (building.isEmpty) return room;

    final upperCaseRoom = room.toUpperCase();
    final upperCaseBuilding = building.toUpperCase();
    final roomIncludesBuilding = upperCaseRoom.startsWith(upperCaseBuilding);
    if (roomIncludesBuilding) return room;
    return '$building $room';
  }

  String? formatDate(String? date) {
    if (date == null) return null;

    String month = date.substring(5, 7);
    String day = date.substring(8);
    if (day.startsWith("0")) day = day.substring(1);

    switch (month) {
      case "01":
        month = "January";
        break;
      case "02":
        month = "February";
        break;
      case "03":
        month = "March";
        break;
      case "04":
        month = "April";
        break;
      case "05":
        month = "May";
        break;
      case "06":
        month = "June";
        break;
      case "07":
        month = "July";
        break;
      case "08":
        month = "August";
        break;
      case "09":
        month = "September";
        break;
      case "10":
        month = "October";
        break;
      case "11":
        month = "November";
        break;
      case "12":
        month = "December";
        break;
    }

    return month + " " + day;
  }
}
