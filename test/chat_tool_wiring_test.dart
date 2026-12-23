import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/assignments/domain/assignment.dart';
import 'package:lemontrackai/features/chat/data/local/chat_repository_local.dart';
import 'package:lemontrackai/features/chat/domain/message.dart';
import 'package:lemontrackai/features/chat/presentation/pending_action.dart';
import 'package:lemontrackai/providers/ai_engine_provider.dart';
import 'package:lemontrackai/providers/repository_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _toolCallResponse(
    String id, String action, Map<String, dynamic> args) =>
    {
      'choices': [
        {
          'message': {
            'content': null,
            'tool_calls': [
              {
                'id': id,
                'function': {
                  'name': 'apply_action',
                  'arguments': jsonEncode({'action': action, 'args': args}),
                },
              },
            ],
          },
        },
      ],
    };

Map<String, dynamic> _textResponse(String text) => {
      'choices': [
        {
          'message': {'content': text},
        },
      ],
    };

Future<bool> _waitUntil(bool Function() cond,
    {Duration timeout = const Duration(seconds: 5)}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    if (cond()) return true;
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  return cond();
}

const _seedDue = '2026-12-30T09:00:00.000';

void main() {
  late HttpServer server;
  late String baseUrl;
  final responses = <Map<String, dynamic>>[];

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    responses.clear();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://${server.address.address}:${server.port}';
    server.listen((request) async {
      await utf8.decoder.bind(request).join();
      final body = responses.isNotEmpty
          ? responses.removeAt(0)
          : _textResponse('nothing to say');
      request.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(body))
        ..close();
    });
  });

  tearDown(() => server.close(force: true));

  /// Creates the container with the AI config pre-seeded in mock prefs, so
  /// AiEngineNotifier._load() lands on the custom provider without a
  /// mid-flight rebuild (a rebuild would poison LocalChatRepository's Ref).
  ProviderContainer container() {
    SharedPreferences.setMockInitialValues({
      'ai_provider': 'custom',
      'ai_custom_base_url': baseUrl,
      'ai_custom_api_key': 'k',
      'ai_custom_model': 'm1',
    });
    return ProviderContainer();
  }

  /// Waits until the AI engine loaded the seeded custom config.
  Future<void> _waitEngineLoaded(ProviderContainer c) async {
    final ok = await _waitUntil(() =>
        c.read(aiEngineProvider).provider == AiProvider.custom &&
        c.read(aiEngineProvider).customBaseUrl == baseUrl);
    expect(ok, isTrue);
  }

  test('destructive action asks, confirm deletes and persists reply',
      () async {
    final c = container();
    addTearDown(c.dispose);
    await _waitEngineLoaded(c);

    final repo = c.read(chatRepositoryProvider) as LocalChatRepository;
    final thread = await repo.createThread();

    // Seed one assignment so we can prove deletion happens only on confirm.
    final assignmentRepo = c.read(assignmentRepositoryProvider);
    await assignmentRepo.createAssignment(Assignment(
      id: 'seed-1',
      title: 'Biology lab report',
      subject: 'Biology',
      dueDate: DateTime.parse(_seedDue),
    ));

    responses.addAll([
      _toolCallResponse('call_1', 'delete_assignment', {'id': 'seed-1'}),
      _textResponse('Deleted it.'),
    ]);

    final sendFuture = repo.sendMessage(thread.id, 'delete my assignment');
    final pendingAppeared =
        await _waitUntil(() => c.read(pendingAiActionProvider) != null);
    expect(pendingAppeared, isTrue);

    final pending = c.read(pendingAiActionProvider)!;
    expect(pending.action.action, 'delete_assignment');
    expect(pending.threadId, thread.id);
    expect(pending.summary, contains('Biology lab report'));

    // Nothing deleted yet.
    var all = await assignmentRepo.getAllAssignments();
    expect(all, hasLength(1));

    c.read(pendingAiActionProvider.notifier).resolve(true);
    final reply = await sendFuture;

    all = await assignmentRepo.getAllAssignments();
    expect(all, isEmpty);
    expect(reply.content, 'Deleted it.');

    // Persisted roles are user/assistant only.
    final messages = await repo.getMessages(thread.id);
    for (final m in messages) {
      expect(m.role, anyOf(MessageRole.user, MessageRole.assistant),
          reason: 'role ${m.role.name} must not be persisted');
    }
  });

  test('declined destructive action leaves data intact', () async {
    final c = container();
    addTearDown(c.dispose);
    await _waitEngineLoaded(c);

    final repo = c.read(chatRepositoryProvider) as LocalChatRepository;
    final thread = await repo.createThread();
    final assignmentRepo = c.read(assignmentRepositoryProvider);
    await assignmentRepo.createAssignment(Assignment(
      id: 'seed-1',
      title: 'Biology lab report',
      subject: 'Biology',
      dueDate: DateTime.parse(_seedDue),
    ));

    responses.addAll([
      _toolCallResponse('call_2', 'delete_assignment', {'id': 'seed-1'}),
    ]);

    final sendFuture = repo.sendMessage(thread.id, 'no wait, cancel');
    await _waitUntil(() => c.read(pendingAiActionProvider) != null);
    c.read(pendingAiActionProvider.notifier).resolve(false);
    final reply = await sendFuture;

    final all = await assignmentRepo.getAllAssignments();
    expect(all, hasLength(1));
    expect(reply.content, isNotEmpty);
  });

  test('non-destructive create runs without confirmation', () async {
    final c = container();
    addTearDown(c.dispose);
    await _waitEngineLoaded(c);

    final repo = c.read(chatRepositoryProvider) as LocalChatRepository;
    final thread = await repo.createThread();

    responses.addAll([
      _toolCallResponse('call_3', 'create_assignment', {
        'title': 'Homework',
        'subject': 'Math',
        'dueDate': '2027-02-01T09:00:00.000',
      }),
      _textResponse('Added your homework.'),
    ]);

    final reply = await repo.sendMessage(thread.id, 'add homework due feb 1');

    expect(c.read(pendingAiActionProvider), isNull);
    final all = await c.read(assignmentRepositoryProvider).getAllAssignments();
    expect(all.single.title, 'Homework');
    expect(reply.content, 'Added your homework.');
  });
}
