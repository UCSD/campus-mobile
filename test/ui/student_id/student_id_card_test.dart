import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/models/student_id_name.dart';
import 'package:campus_mobile_experimental/core/models/student_id_profile.dart';
import 'package:campus_mobile_experimental/core/providers/cards.dart';
import 'package:campus_mobile_experimental/core/providers/student_id.dart';
import 'package:campus_mobile_experimental/ui/student_id/student_id_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('Brix Sans')
          ..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansMedium.otf'))
          ..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansBold.otf')))
        .load();
  });

  testWidgets('flip control stays below photo and names its destination', (tester) async {
    final semantics = tester.ensureSemantics();
    await showCard(tester, TestStudentId());
    final toggle = find.widgetWithText(TextButton, 'tap to flip');
    final photo = tester.getRect(find.byKey(const ValueKey('student-id-photo')));
    expect(tester.getRect(toggle).top, greaterThanOrEqualTo(photo.bottom));
    expect(tester.getSize(toggle).height, greaterThanOrEqualTo(48));
    expect(find.bySemanticsLabel('Show back of Student ID'), findsOneWidget);
    expect(find.text('Sample Student'), findsOneWidget);
    expect(find.text('Computer Science'), findsOneWidget);
    expect(find.byKey(const ValueKey('student-id-inline-barcode')), findsNothing);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Show front of Student ID'), findsOneWidget);
    expect(find.text('Sample Student'), findsNothing);
    await tester.tap(find.text('tap to flip'));
    await tester.pumpAndSettle();
    expect(find.text('Sample Student'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('back barcode opens the accessible scanning dialog', (tester) async {
    await showCard(tester, TestStudentId());
    await tester.tap(find.text('tap to flip'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('student-id-inline-barcode')), findsOneWidget);
    await tester.tap(find.text('tap for easier scanning'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('student-id-scanning-area')), findsOneWidget);
    expect(find.byTooltip('Close barcode'), findsOneWidget);
    await tester.tap(find.byTooltip('Close barcode'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing barcode leaves back contacts and TSN visible', (tester) async {
    final student = TestStudentId()..profile.barcode = '';
    await showCard(tester, student);
    expect(find.text('Barcode unavailable'), findsNothing);
    await tester.tap(find.text('tap to flip'));
    await tester.pumpAndSettle();
    expect(find.text('Barcode unavailable'), findsOneWidget);
    expect(find.byKey(const ValueKey('student-id-tsn')), findsOneWidget);
    expect(find.textContaining('Emergency', findRichText: true), findsWidgets);
    student.profileLoading = true;
    student.notifyListeners();
    await tester.pump();
    expect(find.text('Barcode unavailable'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('TSN loading, retry and retained refresh states stay reachable', (tester) async {
    final student = TestStudentId()
      ..profile.tsn = ''
      ..tsnLoading = true;
    await showCard(tester, student);
    await tester.tap(find.text('tap to flip'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Loading...', findRichText: true), findsOneWidget);
    expect(find.text('Retry TSN'), findsNothing);
    student.tsnLoading = false;
    student.notifyListeners();
    await tester.pump();
    await tester.ensureVisible(find.text('Retry TSN'));
    await tester.tap(find.text('Retry TSN'));
    expect(student.tsnRetries, 1);
    student.profile.tsn = '001234567';
    student.tsnFailure = 'Failed refresh';
    student.notifyListeners();
    await tester.pump();
    expect(find.textContaining('001234567', findRichText: true), findsOneWidget);
    expect(find.text('Could not refresh TSN'), findsOneWidget);
    expect(find.text('Retry TSN'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final variant in [(600.0, 1.0, 3), (390.0, 1.0, 2), (320.0, 1.0, 1), (390.0, 1.5, 1)]) {
    testWidgets('back positions fit ${variant.$3} columns at ${variant.$1}px and ${variant.$2} scale', (tester) async {
      await showCard(tester, TestStudentId(), width: variant.$1, scale: variant.$2, dark: variant.$2 > 1);
      await tester.tap(find.text('tap to flip'));
      await tester.pumpAndSettle();
      final names = [
        'UC San Diego Police',
        'Emergency',
        'Community Svc. Off. Escort',
        'Counseling and Psychological Svcs',
        'Campus Emergency Status',
        'Sexual Assault Resource Center',
      ];
      final rects = [for (final name in names) tester.getRect(find.byKey(ValueKey('student-id-contact-$name')))];
      for (var index = 0; index < rects.length; index++) {
        if (index % variant.$3 != 0) {
          expect(rects[index].top, closeTo(rects[index - 1].top, 0.1));
          expect(rects[index].left, greaterThan(rects[index - 1].left));
        } else if (index > 0) {
          expect(rects[index].top, greaterThan(rects[index - 1].top));
        }
      }
      final contacts = tester.getRect(find.byKey(const ValueKey('student-id-contacts')));
      final lifeline = tester.getRect(find.byKey(const ValueKey('student-id-contact-988 Suicide & Crisis Lifeline')));
      expect(lifeline.left, closeTo(contacts.left, 0.1));
      expect(lifeline.right, closeTo(contacts.right, 0.1));
      expect(lifeline.top, greaterThan(rects.last.bottom));
      expect(find.textContaining('Trevor', findRichText: true), findsNothing);
      final barcode = tester.getRect(find.byKey(const ValueKey('student-id-inline-barcode')));
      final tsn = tester.getRect(find.byKey(const ValueKey('student-id-tsn')));
      expect(barcode.top, greaterThan(contacts.bottom));
      expect(tsn.top, greaterThan(contacts.bottom));
      if (variant.$1 == 600) {
        expect(tsn.right, lessThan(barcode.left));
      } else {
        expect(tsn.top, greaterThan(barcode.bottom));
      }
      final footer = tester.getRect(find.byKey(const ValueKey('student-id-ownership')));
      expect(footer.top, greaterThan(tsn.bottom));
      expect(find.text('tritoncash.ucsd.edu'), findsOneWidget);
      for (final element in find.byType(RichText).evaluate()) {
        final paragraph = element.renderObject;
        if (paragraph is RenderParagraph)
          expect(paragraph.didExceedMaxLines, isFalse, reason: paragraph.text.toPlainText());
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('TritonCash link opens its HTTPS URL externally', (tester) async {
    final previous = UrlLauncherPlatform.instance;
    final launcher = TestUrlLauncher();
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = previous);
    await showCard(tester, TestStudentId());
    await tester.tap(find.text('tap to flip'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('tritoncash.ucsd.edu'));
    await tester.tap(find.text('tritoncash.ucsd.edu'));
    await tester.pumpAndSettle();
    expect(launcher.lastUrl, 'https://tritoncash.ucsd.edu');
    expect(launcher.lastMode, PreferredLaunchMode.externalApplication);
    expect(tester.takeException(), isNull);
  });

  for (final tsn in ['', '001234567']) {
    testWidgets('back stays reachable with TSN "$tsn" and no other verification data', (tester) async {
      final student = TestStudentId()
        ..nameAvailable = false
        ..profile = StudentIdProfileModel(tsn: tsn);
      await showCard(tester, student);
      await tester.tap(find.text('tap to flip'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('student-id-tsn')), findsOneWidget);
      expect(find.byKey(const ValueKey('student-id-contacts')), findsOneWidget);
      expect(find.text('Retry TSN'), tsn.isEmpty ? findsOneWidget : findsNothing);
      expect(find.text('An error occurred, please try again.'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('scanning dialog stops displaying barcode after a session change', (tester) async {
    final student = TestStudentId();
    await showCard(tester, student);
    await tester.tap(find.text('tap to flip'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('tap for easier scanning'));
    await tester.tap(find.text('tap for easier scanning'));
    await tester.pumpAndSettle();
    student.testSession++;
    student.notifyListeners();
    await tester.pump();
    expect(find.byKey(const ValueKey('student-id-scanning-area')), findsNothing);
    expect(find.text('Barcode unavailable'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('both sides have labeled controls and adequate touch targets', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await showCard(tester, TestStudentId());
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await tester.tap(find.text('tap to flip'));
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      expect(find.bySemanticsLabel('Show front of Student ID'), findsOneWidget);
    } finally {
      semantics.dispose();
    }
  });

  for (final size in [const Size(320, 900), const Size(900, 500)]) {
    testWidgets('scanning dialog fits ${size.width}x${size.height}', (tester) async {
      await showCard(tester, TestStudentId(), width: size.width, height: size.height);
      await tester.tap(find.text('tap to flip'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('tap for easier scanning'));
      await tester.tap(find.text('tap for easier scanning'));
      await tester.pumpAndSettle();
      final rotation = tester.widget<RotatedBox>(
        find.descendant(of: find.byKey(const ValueKey('student-id-scanning-area')), matching: find.byType(RotatedBox)),
      );
      expect(rotation.quarterTurns, size.width < size.height ? 1 : 0);
      expect(tester.takeException(), isNull);
    });
  }
}

Future<void> showCard(
  WidgetTester tester,
  TestStudentId student, {
  double width = 390,
  double height = 1000,
  double scale = 1,
  bool dark = false,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<StudentIdDataProvider>.value(value: student),
        ChangeNotifierProvider<CardsDataProvider>(create: (_) => TestCards()),
      ],
      child: MaterialApp(
        theme: ThemeData(
          useMaterial3: false,
          brightness: dark ? Brightness.dark : Brightness.light,
          fontFamily: 'Brix Sans',
          textTheme: TextTheme(
            bodySmall: (dark ? descriptiveTextSmallDark : descriptiveTextSmallLight).copyWith(fontFamily: 'Brix Sans'),
          ),
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(padding: const EdgeInsets.all(8), child: StudentIdCard()),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

class TestStudentId extends StudentIdDataProvider {
  StudentIdProfileModel profile = StudentIdProfileModel.fromJson({
    'TSN': '012345678901',
    'Barcode': '21822059918849',
    'Classification_Type': 'Student',
    'UG_Primary_Major_Current': 'Computer Science',
    'College_Current': 'Graduate Division',
  });
  bool profileLoading = false;
  bool tsnLoading = false;
  String? tsnFailure;
  int tsnRetries = 0;
  int testSession = 0;
  bool nameAvailable = true;
  @override
  int get sessionId => testSession;
  @override
  String get tsn => profile.tsn;
  @override
  bool get hasTsn => tsn.isNotEmpty;
  @override
  bool get isTsnLoading => tsnLoading;
  @override
  String? get tsnError => tsnFailure;
  @override
  bool get hasAuthenticatedSession => true;
  @override
  void fetchTsn() => tsnRetries++;
  @override
  StudentIdProfileModel get studentIdProfileModel => profile;
  @override
  StudentIdNameModel get studentIdNameModel =>
      nameAvailable ? StudentIdNameModel(firstName: 'Sample', lastName: 'Student') : StudentIdNameModel();
  @override
  bool get hasName => nameAvailable;
  @override
  bool get hasBarcode => profile.barcode.isNotEmpty;
  @override
  bool get isProfileLoading => profileLoading;
  @override
  bool get hasPendingWork => profileLoading;
}

class TestCards extends CardsDataProvider {
  @override
  Map<String, bool> get cardStates => {'student_id': true};
}

class TestUrlLauncher extends UrlLauncherPlatform {
  String? lastUrl;
  PreferredLaunchMode? lastMode;
  @override
  get linkDelegate => null;
  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    lastUrl = url;
    lastMode = options.mode;
    return true;
  }
}
