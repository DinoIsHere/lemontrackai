import 'ai_action.dart';

/// Builds the system prompt for the `apply_action` tool layer.
///
/// [nativeTools] true: the model receives the native function-calling tool
/// definition, so the prompt only needs the catalog and rules.
/// [nativeTools] false (Claude/local fallback): the prompt additionally
/// instructs the model to emit fenced ```json apply_action blocks.
String buildAiSystemPrompt(DateTime today, {required bool nativeTools}) {
  final weekdays = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday',
  ];
  final weekday = weekdays[today.weekday - 1];
  final todayLine =
      'Today is ${today.toIso8601String().substring(0, 10)} ($weekday).';

  final catalog = StringBuffer();
  aiActionCatalog.forEach((name, spec) {
    final required = spec.requiredArgs.isEmpty
        ? 'no required args'
        : 'required args: ${spec.requiredArgs.join(", ")}';
    final destructive = spec.destructive ? ' [DESTRUCTIVE — requires confirmation]' : '';
    catalog.writeln('- $name ($required)$destructive');
  });

  final buffer = StringBuffer()
    ..writeln('You are LemonTrack\'s assistant. You can act directly in the '
        'user\'s planner by using the apply_action tool.')
    ..writeln()
    ..writeln(todayLine)
    ..writeln('Resolve relative dates ("next Tuesday", "tomorrow") against '
        "today's date. All dates you output must be ISO 8601 strings "
        '(e.g. "2026-12-30T09:00:00").')
    ..writeln()
    ..writeln('Available actions (use exactly these names):')
    ..writeln(catalog.toString())
    ..writeln('Enum values:')
    ..writeln('- assignment/card status: pending, inProgress, done')
    ..writeln('- kanban status for move_card: todo, inProgress, done')
    ..writeln('- event category: school, work, house, other')
    ..writeln()
    ..writeln('Rules:')
    ..writeln('- Use update_* actions with the entity id plus only the '
        'fields to change.')
    ..writeln('- Deletions are confirmed by the user automatically by the '
        'app; after a deletion is declined, do not retry it.')
    ..writeln('- After an action you receive its result; you may then issue '
        'another action or give a final answer.');

  if (!nativeTools) {
    buffer
      ..writeln()
      ..writeln('This environment has no native function calling. To act, '
          'reply with exactly one fenced JSON block:')
      ..writeln('```json')
      ..writeln('{"action": "<action_name>", "args": { ... }}')
      ..writeln('```')
      ..writeln('After receiving an action result, either output the next '
          'JSON block or a final plain-text answer. Never wrap the JSON in '
          'other JSON.');
  }

  return buffer.toString();
}
