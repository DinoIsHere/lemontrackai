import 'package:astryx_ui/astryx_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/core/theme/astryx_theme.dart';
import 'package:lemontrackai/features/chat/domain/message.dart';
import 'package:lemontrackai/features/chat/presentation/widgets/message_bubble.dart';

void main() {
  testWidgets('assistant bubbles list their tool trace', (tester) async {
    await tester.pumpWidget(AstryxThemeProvider(
      theme: GeminiTheme.theme,
      mode: AstryxColorMode.dark,
      child: MaterialApp(
        home: Scaffold(
          body: MessageBubble(
            message: Message(
              id: 'm1',
              threadId: 't1',
              role: MessageRole.assistant,
              content: 'Done.',
              timestamp: DateTime(2026, 12, 16),
              trace: const ['Created event \'Study\''],
            ),
          ),
        ),
      ),
    ));

    expect(find.text('Done.'), findsOneWidget);
    expect(find.text('Created event \'Study\''), findsOneWidget);
  });
}
