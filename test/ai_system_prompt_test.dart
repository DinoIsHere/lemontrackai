import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/data/ai_actions/ai_action.dart';
import 'package:lemontrackai/features/chat/data/ai_actions/ai_system_prompt.dart';

void main() {
  final prompt = buildAiSystemPrompt(DateTime(2026, 12, 23), nativeTools: true);
  final fallbackPrompt =
      buildAiSystemPrompt(DateTime(2026, 12, 23), nativeTools: false);

  test('states today and weekday', () {
    expect(prompt, contains('Today is 2026-12-23'));
    expect(prompt, contains('Tuesday'));
  });

  test('contains all 17 action names', () {
    for (final name in aiActionCatalog.keys) {
      expect(prompt, contains(name), reason: 'missing $name');
    }
  });

  test('requires ISO 8601 dates', () {
    expect(prompt.toLowerCase(), contains('iso 8601'));
  });

  test('text protocol only in non-native mode', () {
    expect(fallbackPrompt, contains('```json'));
    expect(prompt, isNot(contains('```json')));
  });
}
