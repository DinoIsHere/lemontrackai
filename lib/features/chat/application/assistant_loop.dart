import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/ai_engine_provider.dart';
import '../../../providers/assistant_providers.dart';
import '../../kanban/presentation/kanban_controller.dart';
import '../../schedule/presentation/schedule_controller.dart';
import '../../timeblock/presentation/time_block_controller.dart';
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

    final engine = ref.read(aiEngineProvider);
    final engineKey = '${engine.provider.name}/${engine.activeModel}';
    var tools = ref.read(toolsUnavailableProvider).contains(engineKey)
        ? const <ToolSchema>[]
        : registry.schemas;

    var rounds = 0;
    var executed = 0;

    try {
      while (rounds < maxModelRoundTrips) {
        rounds++;
        final reply = await _send(
          working,
          tools,
          engineKey,
          canFallback: trace.isEmpty,
          onFallback: () => tools = const [],
        );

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
          String content;
          if (executed >= maxToolExecutions) {
            content = jsonEncode({'ok': false, 'error': 'step limit reached'});
          } else {
            executed++;
            content = await _execute(call, trace);
          }
          working.add({
            'role': 'tool',
            'call_id': call.id,
            'name': call.name,
            'content': content,
          });
        }
      }
      return AssistantOutcome(
        text: 'Stopped after $maxModelRoundTrips steps.',
        trace: trace,
      );
    } catch (e) {
      return AssistantOutcome(text: 'Stopped after $rounds steps: $e', trace: trace);
    }
  }

  Future<ModelReply> _send(
    List<Map<String, dynamic>> messages,
    List<ToolSchema> tools,
    String engineKey, {
    required bool canFallback,
    required void Function() onFallback,
  }) async {
    try {
      return await client.sendWithTools(messages: messages, tools: tools);
    } on ToolsUnsupportedException {
      if (!canFallback) rethrow;
      ref
          .read(toolsUnavailableProvider.notifier)
          .update((unavailable) => {...unavailable, engineKey});
      onFallback();
      return client.sendWithTools(messages: messages, tools: const []);
    }
  }

  Future<String> _execute(ToolCall call, List<String> trace) async {
    final tool = registry.byName(call.name);
    if (tool == null) {
      trace.add('Failed: unknown tool ${call.name}');
      return jsonEncode({'ok': false, 'error': 'unknown tool ${call.name}'});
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
    if (result.ok && tool.mutatesData) {
      ref.invalidate(timeBlockControllerProvider);
      ref.invalidate(kanbanControllerProvider);
      ref.invalidate(scheduleControllerProvider);
    }
    return jsonEncode(result.toJson());
  }
}
