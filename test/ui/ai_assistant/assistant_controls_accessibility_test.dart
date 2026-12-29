import 'package:campus_mobile_experimental/core/providers/chat_provider.dart';
import 'package:campus_mobile_experimental/core/providers/user.dart';
import 'package:campus_mobile_experimental/ui/ai_assistant/ai_assistant_view.dart';
import 'package:campus_mobile_experimental/ui/ai_assistant/chat_composer.dart';
import 'package:campus_mobile_experimental/ui/dining/payment_filter_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final enabled in [false, true]) {
    testWidgets('send control has an accessible name when enabled=$enabled', (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ChatComposer(onSubmitted: (_) async => true, enabled: enabled, isSending: false),
            ),
          ),
        );
        expect(
          tester.getSemantics(find.byTooltip('Send message')).getSemanticsData().tooltip,
          contains('Send message'),
        );
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    });
  }

  testWidgets('history, new chat and drawer close expose their actions', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      final user = UserDataProvider();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<UserDataProvider>.value(value: user),
            ChangeNotifierProvider<ChatProvider>(create: (_) => ChatProvider(user)),
          ],
          child: const MaterialApp(home: AIAssistantView()),
        ),
      );
      await tester.pumpAndSettle();
      for (final label in ['Chat history', 'New chat']) {
        expect(tester.getSemantics(find.byTooltip(label)).getSemanticsData().tooltip, contains(label));
      }
      await tester.tap(find.byTooltip('Chat history'));
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.byTooltip('Close chat history')).getSemanticsData().tooltip,
        contains('Close chat history'),
      );
      await tester.tap(find.byTooltip('Close chat history'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Chat history').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      user.dispose();
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('payment filter is named and retains a standard touch target', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(floatingActionButton: PaymentFilterButton())));
      expect(
        tester.getSemantics(find.byTooltip('Filter by payment')).getSemanticsData().tooltip,
        contains('Filter by payment'),
      );
      expect(tester.getSize(find.byType(FloatingActionButton)).width, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    } finally {
      semantics.dispose();
    }
  });
}
