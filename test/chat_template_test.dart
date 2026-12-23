import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/core/local_engine/chat_template.dart';

void main() {
  test('formats ChatML with system prompt', () {
    final p = buildChatPrompt([(role: 'user', content: 'hi')]);
    expect(p, contains('<|im_start|>user\nhi<|im_end|>'));
    expect(p, endsWith('<|im_start|>assistant\n'));
  });

  test('blank user message yields empty prompt', () {
    expect(buildChatPrompt([(role: 'user', content: '   ')]), '');
  });

  test('trims oldest messages beyond budget, keeps last user message', () {
    final msgs = List.generate(
      50,
      (i) => (role: 'user', content: 'message $i with padding' * 20),
    );
    final p = buildChatPrompt(
      [...msgs, (role: 'user', content: 'final question')],
      budgetChars: 6000,
    );
    expect(p.length, lessThan(6600));
    expect(p, contains('final question'));
    expect(p, isNot(contains('message 0 with padding')));
  });
}
