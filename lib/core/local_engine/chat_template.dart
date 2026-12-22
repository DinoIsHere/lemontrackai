/// Builds a ChatML prompt from chat history for on-device models.
///
/// Contract (Nov Plan 1 Task 4):
/// - ChatML with a system prompt, ending ready for the assistant turn.
/// - Blank last user message yields an empty prompt (no native call).
/// - Oldest messages are trimmed past [budgetChars]; the last message is
///   always kept.
String buildChatPrompt(
  List<({String role, String content})> messages, {
  int budgetChars = 6000,
}) {
  if (messages.isEmpty) return '';
  final last = messages.last;
  if (last.role == 'user' && last.content.trim().isEmpty) return '';

  const system =
      '<|im_start|>system\nYou are LemonTrack, a helpful local AI assistant.<|im_end|>\n';
  const assistantHeader = '<|im_start|>assistant\n';

  final blocks = <String>[
    system,
    for (final m in messages)
      '<|im_start|>${m.role}\n${m.content}<|im_end|>\n',
  ];

  String render() => '${blocks.join()}$assistantHeader';

  // Trim oldest non-system blocks, always keeping system + last message.
  while (blocks.length > 2 && render().length > budgetChars) {
    blocks.removeAt(1);
  }
  return render();
}
