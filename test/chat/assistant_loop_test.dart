import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/application/assistant_loop.dart';
import 'package:lemontrackai/features/chat/application/model_reply.dart';
import 'package:lemontrackai/features/chat/tools/assistant_tool.dart';
import 'package:lemontrackai/providers/assistant_providers.dart';
import 'package:lemontrackai/providers/repository_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../tools/fake_repositories.dart';

class FakeModelClient implements ModelClient {
  FakeModelClient(this._replies);
  final List<Object> _replies; // ModelReply entries, or Exceptions to throw
  final List<List<Map<String, dynamic>>> requests = [];

  @override
  Future<ModelReply> sendWithTools({
    required List<Map<String, dynamic>> messages,
    required List<ToolSchema> tools,
  }) async {
    requests.add(messages);
    final next = _replies.removeAt(0);
    if (next is Exception) throw next;
    return next as ModelReply;
  }
}

ProviderContainer _container(FakeModelClient client,
        {FakeScheduleRepository? schedule,
        FakeTimeBlockRepository? blocks,
        FakeKanbanRepository? kanban}) =>
    ProviderContainer(overrides: [
      modelClientProvider.overrideWithValue(client),
      scheduleRepositoryProvider.overrideWithValue(schedule ?? FakeScheduleRepository()),
      timeBlockRepositoryProvider.overrideWithValue(blocks ?? FakeTimeBlockRepository()),
      kanbanRepositoryProvider.overrideWithValue(kanban ?? FakeKanbanRepository()),
    ]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});

  test('a text-only reply passes through with no trace', () async {
    final container = _container(FakeModelClient([const TextModelReply('Hello')]));
    addTearDown(container.dispose);

    final outcome = await container.read(assistantLoopProvider).run(history: [
      {'role': 'user', 'content': 'hi'},
    ]);

    expect(outcome.text, 'Hello');
    expect(outcome.trace, isEmpty);
  });

  test('a tool call is executed before the final text', () async {
    final schedule = FakeScheduleRepository();
    final container = _container(
      FakeModelClient([
        ToolCallsModelReply(
          calls: [
            ToolCall(
              id: 'call_1',
              name: 'create_event',
              argumentsJson:
                  '{"title":"Study","start":"2026-12-16T10:00:00","end":"2026-12-16T11:00:00"}',
            )
          ],
          rawAssistantContent: const [],
        ),
        const TextModelReply('Done.'),
      ]),
      schedule: schedule,
    );
    addTearDown(container.dispose);

    final outcome = await container.read(assistantLoopProvider).run(history: [
      {'role': 'user', 'content': 'study tomorrow 10-11'},
    ]);

    expect(outcome.text, 'Done.');
    expect(outcome.trace.single, contains('Study'));
    expect(schedule.items.single.title, 'Study');
  });

  test('malformed arguments become a failed trace line and the loop continues', () async {
    final container = _container(FakeModelClient([
      ToolCallsModelReply(
        calls: [const ToolCall(id: 'c1', name: 'create_event', argumentsJson: '{not json')],
        rawAssistantContent: const [],
      ),
      const TextModelReply('Sorry, that failed.'),
    ]));
    addTearDown(container.dispose);

    final outcome = await container.read(assistantLoopProvider).run(history: [
      {'role': 'user', 'content': 'go'},
    ]);

    expect(outcome.text, 'Sorry, that failed.');
    expect(outcome.trace.single, contains('Failed'));
  });

  test('an unknown tool name is reported back to the model', () async {
    final client = FakeModelClient([
      ToolCallsModelReply(
        calls: [const ToolCall(id: 'c1', name: 'rm_rf', argumentsJson: '{}')],
        rawAssistantContent: const [],
      ),
      const TextModelReply('ok'),
    ]);
    final container = _container(client);
    addTearDown(container.dispose);

    await container.read(assistantLoopProvider).run(history: [
      {'role': 'user', 'content': 'go'},
    ]);

    final toolResult = client.requests.last.last;
    expect(toolResult['role'], 'tool');
    expect(toolResult['content'], contains('unknown tool'));
  });

  test('stops executing after the cap but answers every call', () async {
    final calls = List.generate(
        12,
        (i) => ToolCall(id: 'c$i', name: 'get_day_overview', argumentsJson: '{}'));
    final client = FakeModelClient([
      ToolCallsModelReply(calls: calls, rawAssistantContent: const []),
      const TextModelReply('done'),
    ]);
    final container = _container(client);
    addTearDown(container.dispose);

    final outcome = await container.read(assistantLoopProvider).run(history: [
      {'role': 'user', 'content': 'go'},
    ]);

    expect(outcome.trace, hasLength(10));
    expect(
        client.requests.last.where((m) => m['role'] == 'tool'), hasLength(12));
  });

  test('stops after the round-trip cap', () async {
    final loopReplies = List.generate(
      6,
      (_) => ToolCallsModelReply(
        calls: [const ToolCall(id: 'c', name: 'get_day_overview', argumentsJson: '{}')],
        rawAssistantContent: const [],
      ));
    final container = _container(FakeModelClient(loopReplies));
    addTearDown(container.dispose);

    final outcome = await container.read(assistantLoopProvider).run(history: [
      {'role': 'user', 'content': 'go'},
    ]);

    expect(outcome.text, contains('Stopped after 6 steps'));
  });

  test('a provider error becomes an outcome, not an exception', () async {
    final container = _container(FakeModelClient([Exception('network down')]));
    addTearDown(container.dispose);

    final outcome = await container.read(assistantLoopProvider).run(history: [
      {'role': 'user', 'content': 'go'},
    ]);

    expect(outcome.text, contains('network down'));
  });

  test('a tools rejection falls back to plain chat and is remembered', () async {
    final client = FakeModelClient([
      ToolsUnsupportedException(400, 'tools are not supported'),
      const TextModelReply('plain answer'),
    ]);
    final container = _container(client);
    addTearDown(container.dispose);

    final outcome = await container.read(assistantLoopProvider).run(history: [
      {'role': 'user', 'content': 'hi'},
    ]);

    expect(outcome.text, 'plain answer');
    expect(container.read(toolsUnavailableProvider), isNotEmpty);
  });
}
