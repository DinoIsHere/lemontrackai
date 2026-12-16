import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/application/assistant_loop.dart';
import 'package:lemontrackai/features/chat/application/model_reply.dart';
import 'package:lemontrackai/features/chat/tools/assistant_tool.dart';
import 'package:lemontrackai/providers/assistant_providers.dart';
import 'package:lemontrackai/providers/repository_providers.dart';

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
}
