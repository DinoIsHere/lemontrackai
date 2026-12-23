import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/core/local_engine/lemon_engine.dart';
import 'package:lemontrackai/features/chat/data/ai_chat_service.dart';
import 'package:lemontrackai/providers/ai_engine_provider.dart';

class FakeLemonEngine implements LemonEngine {
  bool _ready = false;

  @override
  bool get isReady => _ready;

  @override
  String? get loadedSource => null;

  @override
  Future<void> load(String modelSource, {LocalLoadProgress? onProgress}) async {
    _ready = true;
  }

  @override
  Stream<String> generate(String prompt) =>
      Stream<String>.fromIterable(const ['Hel', 'lo']);

  @override
  void stop() {}

  @override
  Future<void> unload() async {}

  @override
  void dispose() {}
}

void main() {
  late HttpServer server;
  late String baseUrl;
  Map<String, dynamic>? seenBody;
  Map<String, dynamic> responseBody = {
    'choices': [
      {
        'message': {'content': 'plain answer'},
      },
    ],
  };

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://${server.address.address}:${server.port}';
    server.listen((request) async {
      final raw = await utf8.decoder.bind(request).join();
      seenBody = jsonDecode(raw) as Map<String, dynamic>;
      request.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(responseBody))
        ..close();
    });
  });

  tearDown(() => server.close(force: true));

  AiEngineConfig customConfig() => AiEngineConfig(
        provider: AiProvider.custom,
        customBaseUrl: baseUrl,
        customApiKey: 'k',
        customModel: 'm1',
      );

  test('nativeTools sends apply_action tool and system message', () async {
    final service = AIChatService(customConfig());
    final resp = await service.completeRaw(const [
      {'role': 'system', 'content': 'sys prompt'},
      {'role': 'user', 'content': 'hello'},
    ], nativeTools: true);

    expect(resp.text, 'plain answer');
    expect(resp.nativeAction, isNull);
    final tools = seenBody?['tools'] as List;
    expect((tools.single['function'] as Map)['name'], 'apply_action');
    final messages = seenBody?['messages'] as List;
    expect(messages.first['role'], 'system');
  });

  test('tool_calls response yields parsed nativeAction', () async {
    responseBody = {
      'choices': [
        {
          'message': {
            'content': null,
            'tool_calls': [
              {
                'id': 'call_1',
                'function': {
                  'name': 'apply_action',
                  'arguments': jsonEncode({
                    'action': 'delete_assignment',
                    'args': {'id': 'a1'},
                  }),
                },
              },
            ],
          },
        },
      ],
    };
    final service = AIChatService(customConfig());
    final resp = await service.completeRaw(const [
      {'role': 'user', 'content': 'delete it'},
    ], nativeTools: true);

    expect(resp.text, '');
    expect(resp.nativeAction, isNotNull);
    expect(resp.nativeAction!.action, 'delete_assignment');
    expect(resp.toolCallId, 'call_1');
    expect(resp.rawAssistantMessage, isNotNull);
  });

  test('nativeTools:false omits tools and still includes system', () async {
    final service = AIChatService(customConfig());
    await service.completeRaw(const [
      {'role': 'system', 'content': 'sys'},
      {'role': 'user', 'content': 'hi'},
    ], nativeTools: false);
    expect(seenBody?.containsKey('tools'), isFalse);
  });

  test('local engine ignores nativeTools', () async {
    final service = AIChatService(
      const AiEngineConfig(provider: AiProvider.local),
      localEngine: FakeLemonEngine(),
    );
    final resp = await service.completeRaw(const [
      {'role': 'system', 'content': 'sys prompt'},
      {'role': 'user', 'content': 'hi there'},
    ], nativeTools: true);
    expect(resp.text, 'Hello');
    expect(resp.nativeAction, isNull);
  });
}
