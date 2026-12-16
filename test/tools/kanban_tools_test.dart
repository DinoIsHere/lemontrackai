import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/tools/kanban_tools.dart';
import 'package:lemontrackai/features/kanban/domain/kanban_card.dart';
import 'package:lemontrackai/features/timeblock/domain/time_block.dart';

import 'fake_repositories.dart';

void main() {
  test('create_card appends a card with the next order in its column', () async {
    final kanban = FakeKanbanRepository()
      ..items.add(KanbanCard(id: 'k1', title: 'One', status: KanbanStatus.todo, order: 3));
    final result = await CreateCardTool().execute(toolContext(kanban: kanban),
        {'title': 'Two', 'status': 'todo'});

    expect(result.ok, isTrue);
    final created = kanban.items.firstWhere((c) => c.title == 'Two');
    expect(created.order, 4);
    expect(result.data!['id'], created.id);
  });

  test('update_card moves a card between columns', () async {
    final kanban = FakeKanbanRepository()
      ..items.add(KanbanCard(id: 'k1', title: 'One', status: KanbanStatus.todo));
    final result = await UpdateCardTool().execute(toolContext(kanban: kanban),
        {'id': 'k1', 'status': 'inProgress', 'title': 'Renamed'});

    expect(result.ok, isTrue);
    expect(kanban.items.single.status, KanbanStatus.inProgress);
    expect(kanban.items.single.title, 'Renamed');
  });

  test('link_card_to_block mirrors the link on both sides', () async {
    final kanban = FakeKanbanRepository()
      ..items.add(KanbanCard(id: 'k1', title: 'One', status: KanbanStatus.todo));
    final blocks = FakeTimeBlockRepository()
      ..items.add(TimeBlock(
          id: 'b1', title: 'Work', start: DateTime(2026, 12, 16, 9),
          end: DateTime(2026, 12, 16, 10)));

    final result = await LinkCardToBlockTool().execute(
        toolContext(kanban: kanban, timeBlocks: blocks),
        {'card_id': 'k1', 'block_id': 'b1'});

    expect(result.ok, isTrue);
    expect(kanban.items.single.linkedTimeBlockId, 'b1');
    expect(blocks.items.single.linkedTaskId, 'k1');
  });

  test('link_card_to_block fails when either side is missing', () async {
    final result = await LinkCardToBlockTool()
        .execute(toolContext(), {'card_id': 'k1', 'block_id': 'b1'});
    expect(result.ok, isFalse);
  });
}
