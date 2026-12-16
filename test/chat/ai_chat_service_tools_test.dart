import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/application/model_reply.dart';
import 'package:lemontrackai/features/chat/data/ai_chat_service.dart';
import 'package:lemontrackai/features/chat/tools/assistant_tool.dart';
import 'package:lemontrackai/providers/ai_engine_provider.dart';

Dio _stubDio(Object response, {int statusCode = 200, void Function(RequestOptions)? onRequest}) {
  final dio = Dio();
  dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
    onRequest?.call(options);
    handler.resolve(Response(requestOptions: options, data: response, statusCode: statusCode));
  }));
  return dio;
}

const _tools = [
  ToolSchema(name: 'create_event', description: 'Create', parameters: {'type': 'object'}),
];

void main() {
  test('sendWithTools posts tool definitions and parses text', () async {
    late Map<String, dynamic> sent;
    late String path;
    final dio = _stubDio(
      {'choices': [{'message': {'role': 'assistant', 'content': 'Hi'}}]},
      onRequest: (o) {
        sent = o.data as Map<String, dynamic>;
        path = o.path;
      },
    );
    final service = AIChatService(
      const AiEngineConfig(provider: AiProvider.openAi, openAiKey: 'k', openAiModel: 'gpt-4o-mini'),
      dio: dio,
    );

    final reply = await service.sendWithTools(
      messages: [{'role': 'user', 'content': 'hi'}],
      tools: _tools,
    );

    expect((reply as TextModelReply).text, 'Hi');
    expect(path, contains('/chat/completions'));
    expect((sent['tools'] as List).single['function']['name'], 'create_event');
  });

  test('sendWithTools maps tool calls from the reply', () async {
    final dio = _stubDio({
      'choices': [
        {
          'message': {
            'role': 'assistant',
            'content': null,
            'tool_calls': [
              {'id': 'call_1', 'type': 'function', 'function': {'name': 'create_event', 'arguments': '{}'}}
            ],
          }
        }
      ],
    });
    final service = AIChatService(
      const AiEngineConfig(provider: AiProvider.openAi, openAiKey: 'k'),
      dio: dio,
    );

    final reply = await service.sendWithTools(messages: const [], tools: _tools);
    expect((reply as ToolCallsModelReply).calls.single.id, 'call_1');
  });

  test('sendWithTools converts a tools rejection into ToolsUnsupportedException', () async {
    final dio = Dio();
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      handler.reject(DioException(
        requestOptions: options,
        response: Response(
          requestOptions: options,
          statusCode: 400,
          data: {'error': 'tools are not supported'},
        ),
      ));
    }));
    final service = AIChatService(
      const AiEngineConfig(provider: AiProvider.openAi, openAiKey: 'k'),
      dio: dio,
    );

    await expectLater(
      service.sendWithTools(messages: const [], tools: _tools),
      throwsA(isA<ToolsUnsupportedException>()),
    );
  });

  test('Claude requests carry the system prompt and tool schemas', () async {
    late Map<String, dynamic> sent;
    final dio = _stubDio(
      {'content': [{'type': 'text', 'text': 'Hi'}]},
      onRequest: (o) => sent = o.data as Map<String, dynamic>,
    );
    final service = AIChatService(
      const AiEngineConfig(provider: AiProvider.claude, claudeKey: 'k'),
      dio: dio,
    );

    final reply = await service.sendWithTools(
      messages: [
        {'role': 'system', 'content': 'sys'},
        {'role': 'user', 'content': 'hi'},
      ],
      tools: _tools,
    );

    expect((reply as TextModelReply).text, 'Hi');
    expect(sent['system'], 'sys');
    expect((sent['tools'] as List).single['input_schema'], {'type': 'object'});
  });
}
