import 'dart:convert';

import '../application/model_reply.dart';
import '../tools/assistant_tool.dart';

Map<String, dynamic> openAIToolSchema(ToolSchema tool) => {
      'type': 'function',
      'function': {
        'name': tool.name,
        'description': tool.description,
        'parameters': tool.parameters,
      },
    };

Map<String, dynamic> claudeToolSchema(ToolSchema tool) => {
      'name': tool.name,
      'description': tool.description,
      'input_schema': tool.parameters,
    };

List<Map<String, dynamic>> toOpenAIMessages(List<Map<String, dynamic>> messages) => [
      for (final m in messages)
        switch (m['role']) {
          'assistant_tool_calls' => {
              'role': 'assistant',
              'content': m['text'],
              'tool_calls': m['raw'],
            },
          'tool' => {
              'role': 'tool',
              'tool_call_id': m['call_id'],
              'content': m['content'],
            },
          _ => {'role': m['role'], 'content': m['content']},
        },
    ];

String? claudeSystemPrompt(List<Map<String, dynamic>> messages) {
  final parts = messages
      .where((m) => m['role'] == 'system')
      .map((m) => m['content'] as String)
      .where((s) => s.isNotEmpty);
  return parts.isEmpty ? null : parts.join('\n');
}

List<Map<String, dynamic>> toClaudeMessages(List<Map<String, dynamic>> messages) {
  final out = <Map<String, dynamic>>[];
  for (final m in messages) {
    switch (m['role']) {
      case 'system':
        continue;
      case 'user':
      case 'assistant':
        out.add({'role': m['role'], 'content': m['content']});
      case 'assistant_tool_calls':
        out.add({'role': 'assistant', 'content': m['raw']});
      case 'tool':
        final block = {
          'type': 'tool_result',
          'tool_use_id': m['call_id'],
          'content': m['content'],
        };
        final last = out.isEmpty ? null : out.last;
        if (last != null && last['role'] == 'user' && last['content'] is List) {
          (last['content'] as List).add(block);
        } else {
          out.add({
            'role': 'user',
            'content': [block],
          });
        }
    }
  }
  return out;
}

ModelReply parseOpenAIReply(Map<String, dynamic> response) {
  final choices = response['choices'] as List? ?? const [];
  if (choices.isEmpty) return const TextModelReply('');
  final message = Map<String, dynamic>.from(choices.first['message'] as Map);
  final content = message['content'] as String?;
  final toolCalls = message['tool_calls'] as List?;
  if (toolCalls == null || toolCalls.isEmpty) {
    return TextModelReply(content ?? '');
  }
  return ToolCallsModelReply(
    calls: [
      for (final c in toolCalls)
        ToolCall(
          id: (c as Map)['id'] as String,
          name: c['function']['name'] as String,
          argumentsJson: c['function']['arguments'] as String,
        ),
    ],
    rawAssistantContent: toolCalls,
    text: content,
  );
}

ModelReply parseClaudeReply(Map<String, dynamic> response) {
  final content = (response['content'] as List? ?? const [])
      .cast<Map<String, dynamic>>();
  final text = content
      .where((b) => b['type'] == 'text')
      .map((b) => b['text'] as String)
      .join();
  final toolUses = content.where((b) => b['type'] == 'tool_use').toList();
  if (toolUses.isEmpty) return TextModelReply(text);
  return ToolCallsModelReply(
    calls: [
      for (final b in toolUses)
        ToolCall(
          id: b['id'] as String,
          name: b['name'] as String,
          argumentsJson: jsonEncode(b['input']),
        ),
    ],
    rawAssistantContent: content,
    text: text.isEmpty ? null : text,
  );
}

bool isToolsUnsupported(int statusCode, String body) {
  if (statusCode < 400 || statusCode >= 500) return false;
  final text = body.toLowerCase();
  final mentionsTools = text.contains('tool') || text.contains('function');
  final mentionsRejection = text.contains('not supported') ||
      text.contains('unsupported') ||
      text.contains('does not support') ||
      text.contains('unknown');
  return mentionsTools && mentionsRejection;
}
