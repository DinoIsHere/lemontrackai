import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/data/ai_chat_service.dart';

void main() {
  late HttpServer server;
  late String baseUrl;
  String? seenPath;
  String? seenAuth;
  Map<String, dynamic>? seenBody;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://${server.address.address}:${server.port}';
    server.listen((request) async {
      seenPath = request.uri.path;
      seenAuth = request.headers.value('authorization');
      final raw = await utf8.decoder.bind(request).join();
      seenBody = jsonDecode(raw) as Map<String, dynamic>;
      request.response
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode({
            'choices': [
              {
                'message': {'content': 'hi there'},
              },
            ],
          }),
        )
        ..close();
    });
  });

  tearDown(() => server.close(force: true));

  test('openai-compatible helper posts to /v1/chat/completions with auth', () async {
    final reply = await sendOpenAiCompatibleMessage(
      Dio(),
      baseUrl: baseUrl,
      apiKey: 'test-key',
      model: 'm1',
      message: 'hello',
      history: const [
        {'role': 'user', 'content': 'earlier'},
      ],
    );
    expect(reply, 'hi there');
    expect(seenPath, '/v1/chat/completions');
    expect(seenAuth, 'Bearer test-key');
    expect(seenBody?['model'], 'm1');
    final messages = seenBody?['messages'] as List;
    expect(messages.length, 2);
    expect(messages.last['content'], 'hello');
  });
}
