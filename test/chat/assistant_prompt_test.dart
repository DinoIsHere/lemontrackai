import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/application/assistant_prompt.dart';

void main() {
  test('the prompt carries the current time and the tool rules', () {
    final prompt = buildAssistantSystemPrompt(DateTime(2026, 12, 16, 9, 30));
    expect(prompt, contains('2026-12-16'));
    expect(prompt, contains('get_day_overview'));
    expect(prompt, contains('Never invent ids'));
  });
}
