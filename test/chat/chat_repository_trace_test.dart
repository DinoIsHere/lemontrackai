import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/application/model_reply.dart';
import 'package:lemontrackai/features/chat/tools/assistant_tool.dart';
import 'package:lemontrackai/providers/assistant_providers.dart';
import 'package:lemontrackai/providers/repository_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../tools/fake_repositories.dart';

class _ScriptedClient implements ModelClient {
  _ScriptedClient(this.replies);
  final List<ModelReply> replies;
  int calls = 0;

  @override
  Future<ModelReply> sendWithTools({
    required List<Map<String, dynamic>> messages,
    required List<ToolSchema> tools,
  }) async {
    calls++;
    return replies.removeAt(0);
  }
}

void main() {
  testWidgets('sendMessage persists the loop trace on the assistant message',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final schedule = FakeScheduleRepository();
    final container = ProviderContainer(overrides: [
      modelClientProvider.overrideWithValue(_ScriptedClient([
        ToolCallsModelReply(
          calls: [
            ToolCall(
              id: 'c1',
              name: 'create_event',
              argumentsJson:
                  '{"title":"Study","start":"2026-12-16T10:00:00","end":"2026-12-16T11:00:00"}',
            )
          ],
          rawAssistantContent: const [],
        ),
        const TextModelReply('Scheduled.'),
      ])),
      scheduleRepositoryProvider.overrideWithValue(schedule),
      timeBlockRepositoryProvider.overrideWithValue(FakeTimeBlockRepository()),
      kanbanRepositoryProvider.overrideWithValue(FakeKanbanRepository()),
    ]);
    addTearDown(container.dispose);

    final repo = container.read(chatRepositoryProvider);
    final thread = await repo.createThread();
    final reply = await repo.sendMessage(thread.id, 'study tomorrow 10-11');
    // Flush Riverpod's scheduled refresh timer from the tool's invalidation.
    await tester.pump(const Duration(milliseconds: 100));

    expect(reply.content, 'Scheduled.');
    expect(reply.trace.single, contains('Study'));
    expect(schedule.items.single.title, 'Study');

    final stored = await repo.getMessages(thread.id);
    expect(stored.last.trace, reply.trace);
  });
}
