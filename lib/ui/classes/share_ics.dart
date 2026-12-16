import 'dart:convert';
import 'dart:ui';

import 'package:share_plus/share_plus.dart';

/// Opens the system share sheet with [ics] as a calendar file, so the student
/// can save it to Files, open it in their calendar app, email it, etc.
/// [origin] is where the iPad share popover points.
Future<void> shareIcsFile(String ics, {required String fileName, Rect? origin}) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(utf8.encode(ics), mimeType: 'text/calendar', name: fileName)],
      fileNameOverrides: [fileName],
      subject: 'UC San Diego class schedule',
      sharePositionOrigin: origin,
    ),
  );
}
