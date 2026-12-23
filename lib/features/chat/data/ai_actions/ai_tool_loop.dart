import 'dart:convert';

import 'ai_action.dart';
import 'ai_action_handlers.dart';

/// Raw response from a model completion: its text plus, when the provider
/// supports native function calling, the first parsed apply_action call.
class AiRawResponse {
  final String text;
  final AiAction? nativeAction;

  /// OpenAI tool call id, when [nativeAction] came from a native tool call.
  final String? toolCallId;

  /// The raw assistant message map (with `tool_calls`), echoed back into
  /// the conversation for the `role:"tool"` result message.
  final Map<String, dynamic>? rawAssistantMessage;

  const AiRawResponse(
    this.text, {
    this.nativeAction,
    this.toolCallId,
    this.rawAssistantMessage,
  });
}

/// Asks the human to confirm a destructive action. True → run it.
abstract class AiConfirmationGate {
  Future<bool> confirm(AiAction action);
}

/// The apply_action loop: parse → confirm if destructive → execute → feed
/// the result back, up to [_maxIterations] times, then stop safely.
class AiToolLoop {
  AiToolLoop({required this.complete, required this.execute, required this.gate});

  final Future<AiRawResponse> Function(
    List<Map<String, dynamic>> messages, {
    required bool nativeTools,
  }) complete;
  final Future<AiActionResult> Function(AiAction action) execute;
  final AiConfirmationGate gate;

  static const _maxIterations = 5;

  /// Returns the final assistant text.
  Future<String> run({
    required String userMessage,
    required List<Map<String, String>> history,
    required String systemPrompt,
    required bool nativeTools,
  }) async {
    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': systemPrompt},
      ...history,
      {'role': 'user', 'content': userMessage},
    ];

    for (var iteration = 0; iteration < _maxIterations; iteration++) {
      final resp = await complete(messages, nativeTools: nativeTools);
      final parsed = resp.nativeAction != null
          ? ParsedAction.action(resp.nativeAction!)
          : parseActionFromText(resp.text);

      if (!parsed.ok || parsed.action == null) {
        // Plain text with no attempt at an action is the final reply.
        // JSON-looking text is a malformed action: repair it.
        final looksLikeAction = resp.text.contains('```') ||
            resp.text.trim().startsWith('{') ||
            resp.nativeAction != null;
        if (!looksLikeAction && resp.text.isNotEmpty) return resp.text;
        _appendExchange(messages, resp,
            errorFor: parsed.action,
            errorText:
                'Error: ${parsed.error ?? "response was not a valid action"}. '
                    'Reply with a corrected action or a final answer.',
            nativeTools: nativeTools);
        continue;
      }
      final action = parsed.action!;


      final validationError = validateAiAction(action);
      if (validationError != null) {
        _appendExchange(messages, resp,
            errorFor: action,
            errorText: validationError,
            nativeTools: nativeTools);
        continue;
      }

      if (isDestructive(action.action)) {
        final confirmed = await gate.confirm(action);
        if (!confirmed) {
          _appendExchange(messages, resp,
              errorFor: null,
              errorText:
                  'User declined the deletion. Do not retry it. Answer normally.',
              nativeTools: nativeTools);
          continue;
        }
      }

      AiActionResult result;
      try {
        result = await execute(action);
      } catch (e) {
        result = AiActionResult.err('Action failed: $e');
      }
      if (nativeTools && resp.toolCallId != null &&
          resp.rawAssistantMessage != null) {
        // OpenAI contract: an assistant message with tool_calls must be
        // followed by one role:'tool' message per tool_call id.
        messages.add(resp.rawAssistantMessage!);
        final calls =
            (resp.rawAssistantMessage!['tool_calls'] as List?) ?? const [];
        for (final call in calls) {
          final id = (call as Map)['id']?.toString();
          messages.add({
            'role': 'tool',
            'tool_call_id': id,
            'content': id == resp.toolCallId
                ? jsonEncode({
                    'ok': result.ok,
                    'message': result.message,
                    if (result.data != null) 'data': result.data,
                  })
                : 'Skipped: only one action per message is supported.',
          });
        }
      } else {
        final dataJson =
            result.data != null ? '\n${jsonEncode(result.data)}' : '';
        _appendExchange(messages, resp,
            errorFor: null,
            errorText: 'Action result: ${result.message}$dataJson',
            nativeTools: nativeTools);
      }
    }
    return 'I stopped after several actions to stay safe. Here is where '
        'things stand — ask me to continue.';
  }

  void _appendExchange(
    List<Map<String, dynamic>> messages,
    AiRawResponse resp, {
    required AiAction? errorFor,
    required String errorText,
    required bool nativeTools,
  }) {
    if (nativeTools &&
        resp.toolCallId != null &&
        resp.rawAssistantMessage != null) {
      // Keep the OpenAI tool-message contract intact on error/decline paths.
      messages.add(resp.rawAssistantMessage!);
      messages.add({
        'role': 'tool',
        'tool_call_id': resp.toolCallId,
        'content': errorText,
      });
    } else {
      final assistantText = resp.text.isNotEmpty
          ? resp.text
          : '[action: ${errorFor?.action ?? 'invalid'}]';
      messages.add({'role': 'assistant', 'content': assistantText});
      messages.add({'role': 'user', 'content': errorText});
    }
  }
}
