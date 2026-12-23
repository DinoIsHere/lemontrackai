import 'dart:convert';

/// A single `apply_action` invocation requested by the model.
class AiAction {
  final String action;
  final Map<String, dynamic> args;

  const AiAction(this.action, this.args);
}

/// Result of attempting to parse an action out of a model response.
class ParsedAction {
  final AiAction? action;
  final String? error;

  const ParsedAction.action(AiAction this.action) : error = null;
  const ParsedAction.error(String this.error) : action = null;

  bool get ok => action != null;
}

/// Specification of one action in the `apply_action` catalog.
class AiActionSpec {
  final List<String> requiredArgs;
  final bool destructive;

  const AiActionSpec({required this.requiredArgs, this.destructive = false});
}

/// The v1 action catalog. Arg shapes are documented in
/// docs/superpowers/plans/2026-12-23-ai-tool-calling.md (Task 1).
const Map<String, AiActionSpec> aiActionCatalog = {
  'create_assignment': AiActionSpec(
    requiredArgs: ['title', 'subject', 'dueDate'],
  ),
  'update_assignment': AiActionSpec(
    requiredArgs: ['id'],
  ),
  'delete_assignment': AiActionSpec(
    requiredArgs: ['id'],
    destructive: true,
  ),
  'list_assignments': AiActionSpec(requiredArgs: []),
  'create_event': AiActionSpec(
    requiredArgs: ['title', 'start', 'end', 'category'],
  ),
  'update_event': AiActionSpec(requiredArgs: ['id']),
  'delete_event': AiActionSpec(requiredArgs: ['id'], destructive: true),
  'list_events': AiActionSpec(requiredArgs: ['from', 'to']),
  'create_card': AiActionSpec(requiredArgs: ['title']),
  'update_card': AiActionSpec(requiredArgs: ['id']),
  'move_card': AiActionSpec(requiredArgs: ['id', 'status']),
  'delete_card': AiActionSpec(requiredArgs: ['id'], destructive: true),
  'list_cards': AiActionSpec(requiredArgs: []),
  'create_block': AiActionSpec(requiredArgs: ['title', 'start', 'end']),
  'update_block': AiActionSpec(requiredArgs: ['id']),
  'delete_block': AiActionSpec(requiredArgs: ['id'], destructive: true),
  'list_blocks': AiActionSpec(requiredArgs: []),
};

bool isDestructive(String actionName) =>
    aiActionCatalog[actionName]?.destructive ?? false;

/// Returns an error string when [a] is unknown or missing required args,
/// null when valid. (Deeper validation — dates, enum names — happens in
/// the handlers.)
String? validateAiAction(AiAction a) {
  final spec = aiActionCatalog[a.action];
  if (spec == null) return 'Unknown action "${a.action}"';
  for (final required in spec.requiredArgs) {
    if (!a.args.containsKey(required) || a.args[required] == null) {
      return 'Action "${a.action}" is missing required argument "$required"';
    }
  }
  return null;
}

ParsedAction _actionFromRaw(String name, dynamic decoded) {
  if (name != 'apply_action') {
    return ParsedAction.error('Tool name was "$name", expected "apply_action"');
  }
  if (decoded is! Map<String, dynamic>) {
    return ParsedAction.error('apply_action payload is not a JSON object');
  }
  final action = decoded['action'];
  if (action is! String || action.isEmpty) {
    return ParsedAction.error('apply_action payload has no string "action"');
  }
  final args = decoded['args'];
  final Map<String, dynamic> argsMap =
      args is Map ? Map<String, dynamic>.from(args) : {};
  return ParsedAction.action(AiAction(action, argsMap));
}

/// Parses the first `apply_action` tool call out of an OpenAI-style
/// assistant message map (`message.tool_calls[].function.{name, arguments}`).
ParsedAction parseActionFromToolCall(Map<String, dynamic> assistantMessage) {
  final message = assistantMessage['message'] ?? assistantMessage;
  final toolCalls = message['tool_calls'];
  if (toolCalls is! List || toolCalls.isEmpty) {
    return ParsedAction.error('No tool calls in response');
  }
  for (final call in toolCalls) {
    if (call is! Map) continue;
    final function = call['function'];
    if (function is! Map) continue;
    final name = function['name']?.toString();
    final argumentsRaw = function['arguments'];
    final dynamic decoded;
    if (argumentsRaw is String) {
      try {
        decoded = jsonDecode(argumentsRaw);
      } catch (_) {
        return ParsedAction.error('apply_action arguments are not valid JSON');
      }
    } else {
      decoded = argumentsRaw;
    }
    if (name != null) return _actionFromRaw(name, decoded);
  }
  return ParsedAction.error('No apply_action tool call found');
}

/// Parses an `apply_action` action from plain model text: a fenced
/// ```json block containing an object with a string "action", or the
/// whole text as a JSON object.
ParsedAction parseActionFromText(String text) {
  ParsedAction tryDecode(String candidate) {
    try {
      final decoded = jsonDecode(candidate);
      if (decoded is Map<String, dynamic> &&
          decoded['action'] is String &&
          decoded['action'].isNotEmpty) {
        final args = decoded['args'];
        return ParsedAction.action(
          AiAction(
            decoded['action'] as String,
            args is Map ? Map<String, dynamic>.from(args) : {},
          ),
        );
      }
    } catch (_) {
      // not JSON — fall through
    }
    return ParsedAction.error('No apply_action JSON found in text');
  }

  final fenceStart = text.indexOf('```');
  if (fenceStart != -1) {
    final firstNewline = text.indexOf('\n', fenceStart);
    final fenceEnd = text.indexOf('```', firstNewline == -1 ? fenceStart : firstNewline + 3);
    if (firstNewline != -1 && fenceEnd != -1) {
      final body = text.substring(firstNewline + 1, fenceEnd).trim();
      final result = tryDecode(body);
      if (result.ok) return result;
    }
  }
  return tryDecode(text.trim());
}
