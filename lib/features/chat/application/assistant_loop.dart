import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/assistant_providers.dart';
import '../tools/assistant_tool.dart';
import '../tools/tool_registry.dart';
import 'assistant_prompt.dart';
import 'model_reply.dart';

class AssistantOutcome {
  const AssistantOutcome({required this.text, required this.trace});
  final String text;
  final List<String> trace;
}

class AssistantLoop {
  AssistantLoop({required this.ref, required this.client, required this.registry});

  final Ref ref;
  final ModelClient client;
  final ToolRegistry registry;

  static const int maxModelRoundTrips = 6;
  static const int maxToolExecutions = 10;

  Future<AssistantOutcome> run({required List<Map<String, String>> history}) async {
    final trace = <String>[];
    final working = <Map<String, dynamic>>[
      {'role': 'system', 'content': buildAssistantSystemPrompt(DateTime.now())},
      for (final m in history) {'role': m['role'], 'content': m['content']},
    ];

    while (true) {
      final reply =
          await client.sendWithTools(messages: working, tools: registry.schemas);
      if (reply is TextModelReply) {
        return AssistantOutcome(text: reply.text, trace: trace);
      }
      final toolReply = reply as ToolCallsModelReply;
      working.add({
        'role': 'assistant_tool_calls',
        'text': toolReply.text,
        'raw': toolReply.rawAssistantContent,
      });
      for (final call in toolReply.calls) {
        working.add(await _execute(call, trace));
      }
    }
  }

  Future<Map<String, dynamic>> _execute(ToolCall call, List<String> trace) async {
    final tool = registry.byName(call.name);
    if (tool == null) {
      trace.add('Failed: unknown tool ${call.name}');
      return _toolMessage(call,
          jsonEncode({'ok': false, 'error': 'unknown tool ${call.name}'}));
    }

    ToolResult result;
    try {
      final decoded = call.argumentsJson.trim().isEmpty
          ? <String, dynamic>{}
          : jsonDecode(call.argumentsJson);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('arguments must be a JSON object');
      }
      result = await tool.execute(ref.read(toolContextProvider), decoded);
    } catch (e) {
      result = ToolResult.failure('Tool ${call.name} failed: $e');
    }

    trace.add(result.ok ? result.summary : 'Failed: ${result.error}');
    return _toolMessage(call, jsonEncode(result.toJson()));
  }

  Map<String, dynamic> _toolMessage(ToolCall call, String content) => {
        'role': 'tool',
        'call_id': call.id,
        'name': call.name,
        'content': content,
      };
}
