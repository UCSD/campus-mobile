import 'dart:io';
import 'dart:ui' as ui;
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final flutterRoot =
        Platform.environment['FLUTTER_ROOT'] ??
        File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
    final fontDirectory =
        Platform.environment['STUDENT_ID_TEST_FONT_DIR'] ?? '$flutterRoot/bin/cache/artifacts/material_fonts';
    final roboto = FontLoader('Roboto');
    for (final name in ['roboto-regular.ttf', 'roboto-bold.ttf']) {
      final font = File('$fontDirectory/$name');
      // Some Flutter SDK distributions omit Roboto; use app fonts for CI layout checks.
      roboto.addFont(
        font.existsSync()
            ? font.readAsBytes().then((bytes) => ByteData.sublistView(bytes))
            : rootBundle.load(
                name == 'roboto-bold.ttf'
                    ? 'assets/fonts/HVD Fonts - BrixSansBold.otf'
                    : 'assets/fonts/HVD Fonts - BrixSansMedium.otf',
              ),
      );
    }
    await roboto.load();
    final icons = File('$fontDirectory/materialicons-regular.otf');
    if (icons.existsSync()) {
      await (FontLoader(
        'MaterialIcons',
      )..addFont(icons.readAsBytes().then((bytes) => ByteData.sublistView(bytes)))).load();
    }
    await (FontLoader(
      'Refrigerator Deluxe',
    )..addFont(rootBundle.load('assets/fonts/Refrigerator Deluxe Bold.otf'))).load();
    await (FontLoader('Brix Sans')
          ..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansMedium.otf'))
          ..addFont(rootBundle.load('assets/fonts/HVD Fonts - BrixSansBold.otf')))
        .load();
  });

  testWidgets('front flip occupies the lower-right content area and names its destination', (tester) async {
    final semantics = tester.ensureSemantics();
    await showCard(tester, TestStudentId());
    final toggle = find.byKey(const ValueKey('student-id-flip'));
    final photo = tester.getRect(find.byKey(const ValueKey('student-id-photo')));
    final affiliation = tester.getRect(find.text('Graduate Division'));
    expect(tester.getRect(toggle).overlaps(affiliation), isFalse);
    expect(tester.getRect(toggle).right, closeTo(tester.getRect(find.byType(Divider)).right, 0.1));
    expect(tester.getRect(toggle).left, greaterThan(photo.right));
    expect(tester.getRect(toggle).bottom, greaterThanOrEqualTo(photo.bottom));
    expect(tester.getSize(toggle).height, greaterThanOrEqualTo(48));
    expect(find.byIcon(Icons.swap_horiz), findsOneWidget);
    expect(find.bySemanticsLabel('Show back of Student ID'), findsOneWidget);
    expect(find.text('Sample Student'), findsOneWidget);
    expect(find.text('Computer Science'), findsOneWidget);
    expect(find.byKey(const ValueKey('student-id-inline-barcode')), findsNothing);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Show front of Student ID'), findsOneWidget);
    expect(find.text('Sample Student'), findsNothing);
    await tester.tap(find.text('Flip'));
    await tester.pumpAndSettle();
    expect(find.text('Sample Student'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('front flip uses the bottom of the photo area when details are short', (tester) async {
    final student = TestStudentId()
      ..profile.classificationType = ''
      ..profile.collegeCurrent = '';
    await showCard(tester, student);
    final photo = tester.getRect(find.byKey(const ValueKey('student-id-photo')));
    final flip = tester.getRect(find.byKey(const ValueKey('student-id-flip')));
    expect(flip.bottom, closeTo(photo.bottom, 0.1));
    expect(flip.overlaps(tester.getRect(find.text('Computer Science'))), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('back barcode opens the accessible scanning dialog', (tester) async {
    await showCard(tester, TestStudentId());
    await tester.tap(find.text('Flip'));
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
    await tester.tap(find.text('Flip'));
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
    await tester.tap(find.text('Flip'));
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

  for (final variant in [(600.0, 1.0, 3), (390.0, 1.0, 2), (320.0, 1.0, 1), (390.0, 1.5, 1), (320.0, 2.0, 1)]) {
    testWidgets('back positions fit ${variant.$3} columns at ${variant.$1}px and ${variant.$2} scale', (tester) async {
      await showCard(tester, TestStudentId(), width: variant.$1, scale: variant.$2, dark: variant.$2 > 1);
      final affiliation = tester.getRect(find.text('Graduate Division'));
      final frontFlip = tester.getRect(find.byKey(const ValueKey('student-id-flip')));
      expect(frontFlip.overlaps(affiliation), isFalse);
      expect(frontFlip.right, closeTo(tester.getRect(find.byType(Divider)).right, 0.1));
      await tester.tap(find.text('Flip'));
      await tester.pumpAndSettle();
      final names = [
        'UC San Diego Police',
        'Emergency',
        'Community Svc. Off. Escort',
        'Counseling and Psychological Svcs',
        'Campus Emergency Status',
        'Sexual Assault Resource Center',
        'Suicide & Crisis Lifeline',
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
      expect(find.textContaining('Trevor', findRichText: true), findsNothing);
      final barcode = tester.getRect(find.byKey(const ValueKey('student-id-inline-barcode')));
      final tsn = tester.getRect(find.byKey(const ValueKey('student-id-tsn')));
      expect(barcode.top, greaterThan(contacts.bottom));
      final lifeline = rects.last;
      if (variant.$3 > 1) {
        expect(tsn.top, closeTo(lifeline.top, 0.1));
        expect(tsn.left, greaterThan(lifeline.right));
      } else {
        expect(tsn.top, greaterThan(lifeline.bottom));
      }
      expect(find.text('tritoncash.ucsd.edu'), findsNothing);
      expect(find.text('Flip'), findsOneWidget);
      final flip = tester.getRect(find.byKey(const ValueKey('student-id-flip')));
      expect(flip.left, greaterThan(barcode.right));
      expect(flip.bottom, closeTo(barcode.bottom, 0.1));
      for (final element in find.byType(RichText).evaluate()) {
        final paragraph = element.renderObject;
        if (paragraph is RenderParagraph)
          expect(paragraph.didExceedMaxLines, isFalse, reason: paragraph.text.toPlainText());
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('back flip is beside the barcode and returns to the front', (tester) async {
    await showCard(tester, TestStudentId());
    await tester.tap(find.text('Flip'));
    await tester.pumpAndSettle();
    expect(find.text('tritoncash.ucsd.edu'), findsNothing);
    final barcode = tester.getRect(find.byKey(const ValueKey('student-id-inline-barcode')));
    final flip = tester.getRect(find.byKey(const ValueKey('student-id-flip')));
    expect(flip.left, greaterThan(barcode.right));
    expect(flip.bottom, closeTo(barcode.bottom, 0.1));
    await tester.ensureVisible(find.text('Flip'));
    await tester.tap(find.text('Flip'));
    await tester.pumpAndSettle();
    expect(find.text('Sample Student'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final tsn in ['', '001234567']) {
    testWidgets('back stays reachable with TSN "$tsn" and no other verification data', (tester) async {
      final student = TestStudentId()
        ..nameAvailable = false
        ..profile = StudentIdProfileModel(tsn: tsn);
      await showCard(tester, student);
      await tester.tap(find.text('Flip'));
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
    await tester.tap(find.text('Flip'));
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
      await tester.tap(find.text('Flip'));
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
      await tester.tap(find.text('Flip'));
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

  for (final dark in [false, true]) {
    testWidgets('card controls remain readable and consistent in ${dark ? 'dark' : 'light'} theme', (tester) async {
      final student = TestStudentId()..tsnFailure = 'Failed refresh';
      await showCard(tester, student, dark: dark);
      final background = dark ? darkPrimaryBgColor : lightAccentColor;
      final expectedLink = dark ? linkTextColorDark : linkTextColorLight;
      final bodyColor = dark ? descriptiveTextColorDark : descriptiveTextColorLight;
      expect(contrast(bodyColor, background), greaterThanOrEqualTo(4.5));
      expect(contrast(expectedLink, background), greaterThanOrEqualTo(4.5));
      final affiliation = tester.getRect(find.text('Graduate Division'));
      final frontFlip = tester.getRect(find.byKey(const ValueKey('student-id-flip')));
      expect(frontFlip.overlaps(affiliation), isFalse);
      expect(frontFlip.right, closeTo(tester.getRect(find.byType(Divider)).right, 0.1));
      final flipButton = tester.widget<OutlinedButton>(find.byKey(const ValueKey('student-id-flip')));
      final flipStyle = flipButton.style!;
      final flipForeground = flipStyle.foregroundColor!.resolve({})!;
      final flipBackground = flipStyle.backgroundColor!.resolve({})!;
      expect(flipForeground, dark ? darkPrimaryColor2 : lightPrimaryColor);
      expect(flipBackground, background);
      expect(contrast(flipForeground, flipBackground), greaterThanOrEqualTo(4.5));
      expect(contrast(flipStyle.side!.resolve({})!.color, flipBackground), greaterThanOrEqualTo(3));
      expect(flipStyle.textStyle!.resolve({})!.decoration, isNot(TextDecoration.underline));
      final cardSurface = find.descendant(of: find.byType(Card), matching: find.byType(Material)).first;
      expect(tester.getRect(cardSurface).bottom - frontFlip.bottom, closeTo(8, 0.1));
      await capturePreview(tester, '${dark ? 'dark' : 'light'}-front');
      await tester.tap(find.text('Flip'));
      await tester.pumpAndSettle();
      for (final label in ['tap for easier scanning', 'Retry TSN']) {
        final button = tester.widget<TextButton>(find.widgetWithText(TextButton, label));
        expect(button.style!.foregroundColor!.resolve({}), expectedLink);
        expect(button.style!.textStyle!.resolve({})!.fontSize, 14);
        expect(tester.getSize(find.widgetWithText(TextButton, label)).height, greaterThanOrEqualTo(48));
      }
      final flip = tester.getRect(find.byKey(const ValueKey('student-id-flip')));
      final barcodeRect = tester.getRect(find.byKey(const ValueKey('student-id-inline-barcode')));
      expect(flip.left, greaterThan(barcodeRect.right));
      expect(flip.bottom, closeTo(barcodeRect.bottom, 0.1));
      expect(tester.getRect(cardSurface).bottom - flip.bottom, closeTo(16, 0.1));
      final divider = tester.widget<Divider>(find.byType(Divider));
      expect(divider.color, dark ? listTileDividerColorDark : listTileDividerColorLight);
      final barcode = tester.widget<Container>(find.byKey(const ValueKey('student-id-inline-barcode')));
      expect((barcode.decoration as BoxDecoration).color, Colors.white);
      student.tsnFailure = null;
      student.notifyListeners();
      await tester.pumpAndSettle();
      await capturePreview(tester, '${dark ? 'dark' : 'light'}-back');
      expect(tester.takeException(), isNull);
    });
  }
}

double contrast(Color a, Color b) {
  final first = a.computeLuminance();
  final second = b.computeLuminance();
  return first > second ? (first + 0.05) / (second + 0.05) : (second + 0.05) / (first + 0.05);
}

Future<void> capturePreview(WidgetTester tester, String name) async {
  final directory = Platform.environment['STUDENT_ID_PREVIEW_DIR'];
  if (directory == null) return;
  await tester.runAsync(() async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('student-id-preview')));
    final snapshot = await boundary.toImage(pixelRatio: 2);
    final bytes = await snapshot.toByteData(format: ui.ImageByteFormat.png);
    await File('$directory/student-id-$name.png').writeAsBytes(bytes!.buffer.asUint8List());
    snapshot.dispose();
  });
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
          primaryColor: dark ? darkPrimaryColor : lightPrimaryColor,
          textTheme: (dark ? darkThemeText : lightThemeText).copyWith(
            titleLarge: dark ? cardTitleStyleDark : cardTitleStyleLight,
            titleMedium: dark ? titleMediumDark : titleMediumLight,
            titleSmall: dark ? titleSmallDark : titleSmallLight,
            bodyLarge: dark ? heading2StyleDark : heading2StyleLight,
            bodyMedium: dark ? bodyMediumDark : bodyMediumLight,
            bodySmall: dark ? descriptiveTextSmallDark : descriptiveTextSmallLight,
            labelLarge: dark ? labelLargeStyleDark : labelLargeStyleLight,
            labelMedium: dark ? labelMediumStyleDark : labelMediumStyleLight,
            headlineMedium: dark ? headlineMediumDark : headlineMediumLight,
          ),
          iconTheme: dark ? darkIconTheme : lightIconTheme,
          colorScheme: ColorScheme.fromSwatch(primarySwatch: ColorPrimary).copyWith(
            surface: dark ? darkButtonColor : lightButtonColor,
            brightness: dark ? Brightness.dark : Brightness.light,
            secondary: dark ? lightAccentColor : darkAccentColor,
          ),
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: RepaintBoundary(key: const ValueKey('student-id-preview'), child: StudentIdCard()),
            ),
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
