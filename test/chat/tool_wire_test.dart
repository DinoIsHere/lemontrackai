import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/application/model_reply.dart';
import 'package:lemontrackai/features/chat/data/tool_wire.dart';
import 'package:lemontrackai/features/chat/tools/assistant_tool.dart';

const _schema = ToolSchema(
  name: 'create_event',
  description: 'Create an event',
  parameters: {'type': 'object'},
);

const _openAIText = {
  'choices': [
    {'message': {'role': 'assistant', 'content': 'Hi there'}}
  ],
};

const _openAITools = {
  'choices': [
    {
      'message': {
        'role': 'assistant',
        'content': null,
        'tool_calls': [
          {
            'id': 'call_1',
            'type': 'function',
            'function': {'name': 'create_event', 'arguments': '{"title":"Study"}'},
          }
        ],
      }
    }
  ],
};

const _claudeTools = {
  'content': [
    {'type': 'text', 'text': 'On it'},
    {'type': 'tool_use', 'id': 'toolu_1', 'name': 'create_event', 'input': {'title': 'Study'}},
  ],
};

void main() {
  test('schemas are wrapped per provider', () {
    expect(openAIToolSchema(_schema), {
      'type': 'function',
      'function': {'name': 'create_event', 'description': 'Create an event', 'parameters': {'type': 'object'}},
    });
    expect(claudeToolSchema(_schema), {
      'name': 'create_event',
      'description': 'Create an event',
      'input_schema': {'type': 'object'},
    });
  });

  test('toOpenAIMessages replays tool calls and results', () {
    final neutral = [
      {'role': 'user', 'content': 'plan'},
      {'role': 'assistant_tool_calls', 'text': null, 'raw': [{'id': 'call_1'}]},
      {'role': 'tool', 'call_id': 'call_1', 'name': 'create_event', 'content': '{"ok":true}'},
    ];
    expect(toOpenAIMessages(neutral), [
      {'role': 'user', 'content': 'plan'},
      {'role': 'assistant', 'content': null, 'tool_calls': [{'id': 'call_1'}]},
      {'role': 'tool', 'tool_call_id': 'call_1', 'content': '{"ok":true}'},
    ]);
  });

  test('toClaudeMessages skips system, keeps raw blocks and batches tool results', () {
    final neutral = [
      {'role': 'system', 'content': 'sys'},
      {'role': 'user', 'content': 'plan'},
      {'role': 'assistant_tool_calls', 'text': null, 'raw': [{'type': 'tool_use', 'id': 'toolu_1'}]},
      {'role': 'tool', 'call_id': 'toolu_1', 'name': 'create_event', 'content': '{"ok":true}'},
    ];
    expect(claudeSystemPrompt(neutral), 'sys');
    expect(toClaudeMessages(neutral), [
      {'role': 'user', 'content': 'plan'},
      {'role': 'assistant', 'content': [{'type': 'tool_use', 'id': 'toolu_1'}]},
      {'role': 'user', 'content': [{'type': 'tool_result', 'tool_use_id': 'toolu_1', 'content': '{"ok":true}'}]},
    ]);
  });

  test('parseOpenAIReply returns text or tool calls', () {
    expect((parseOpenAIReply(_openAIText) as TextModelReply).text, 'Hi there');
    final tools = parseOpenAIReply(_openAITools) as ToolCallsModelReply;
    expect(tools.calls.single.name, 'create_event');
    expect(tools.calls.single.argumentsJson, '{"title":"Study"}');
    expect(tools.rawAssistantContent, isA<List>());
  });

  test('parseClaudeReply returns text or tool calls', () {
    const textReply = {
      'content': [
        {'type': 'text', 'text': 'Hi there'}
      ]
    };
    expect((parseClaudeReply(textReply) as TextModelReply).text, 'Hi there');
    final tools = parseClaudeReply(_claudeTools) as ToolCallsModelReply;
    expect(tools.calls.single.id, 'toolu_1');
    expect(tools.calls.single.argumentsJson, '{"title":"Study"}');
    expect(tools.text, 'On it');
  });

  test('isToolsUnsupported only matches tool-related client errors', () {
    expect(isToolsUnsupported(400, '{"error":"tools are not supported"}'), isTrue);
    expect(isToolsUnsupported(404, 'unknown field: functions'), isTrue);
    expect(isToolsUnsupported(401, 'invalid api key'), isFalse);
    expect(isToolsUnsupported(500, 'tools exploded'), isFalse);
  });
}
