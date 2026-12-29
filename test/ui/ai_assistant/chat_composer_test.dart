import 'dart:async';
import 'package:campus_mobile_experimental/core/providers/chat_provider.dart';
import 'package:campus_mobile_experimental/core/providers/user.dart';
import 'package:campus_mobile_experimental/ui/ai_assistant/chat_composer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> show(WidgetTester tester, Future<bool> Function(String) submit, {bool enabled = true}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ChatComposer(onSubmitted: submit, enabled: enabled, isSending: false),
      ),
    ),
  );
}

String draft(WidgetTester tester) => tester.widget<TextField>(find.byType(TextField)).controller!.text;

void main() {
  testWidgets('failed session creation preserves the question outside chat history', (tester) async {
    dotenv.testLoad(fileInput: '');
    final chat = ChatProvider(UserDataProvider());
    await show(tester, chat.sendMessage);
    await tester.enterText(find.byType(TextField), 'Where is Geisel?');
    await tester.tap(find.byType(IconButton));
    await tester.pumpAndSettle();
    expect(chat.messages, isEmpty);
    expect(chat.errorMessage, isNotEmpty);
    expect(draft(tester), 'Where is Geisel?');
    expect(tester.widget<IconButton>(find.byType(IconButton)).onPressed, isNotNull);
    expect(tester.takeException(), isNull);
    chat.dispose();
  });

  testWidgets('accepted submission clears the original draft once', (tester) async {
    final sent = <String>[];
    await show(tester, (message) async {
      sent.add(message);
      return true;
    });
    await tester.enterText(find.byType(TextField), '  Where is Geisel?  ');
    await tester.tap(find.byType(IconButton));
    await tester.pumpAndSettle();
    expect(sent, ['Where is Geisel?']);
    expect(draft(tester), isEmpty);
  });

  testWidgets('pending submission blocks duplicates and does not erase a new draft', (tester) async {
    final result = Completer<bool>();
    var sends = 0;
    await show(tester, (_) {
      sends++;
      return result.future;
    });
    await tester.enterText(find.byType(TextField), 'First question');
    await tester.tap(find.byType(IconButton));
    await tester.pump();
    expect(tester.widget<IconButton>(find.byType(IconButton)).onPressed, isNull);
    await tester.tap(find.byType(IconButton));
    await tester.enterText(find.byType(TextField), 'Next question');
    result.complete(true);
    await tester.pumpAndSettle();
    expect(sends, 1);
    expect(draft(tester), 'Next question');
  });

  testWidgets('unexpected failure retains input and permits retry', (tester) async {
    await show(tester, (_) async => throw StateError('Unavailable'));
    await tester.enterText(find.byType(TextField), 'Question');
    await tester.tap(find.byType(IconButton));
    await tester.pumpAndSettle();
    expect(draft(tester), 'Question');
    expect(find.text('Could not send message. Please try again.'), findsOneWidget);
    expect(tester.widget<IconButton>(find.byType(IconButton)).onPressed, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('completion after leaving the screen does not update disposed state', (tester) async {
    final result = Completer<bool>();
    await show(tester, (_) => result.future);
    await tester.enterText(find.byType(TextField), 'Question');
    await tester.tap(find.byType(IconButton));
    await tester.pumpWidget(const SizedBox());
    result.complete(true);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
