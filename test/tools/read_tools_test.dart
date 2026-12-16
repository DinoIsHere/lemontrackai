import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/tools/read_tools.dart';
import 'package:lemontrackai/features/kanban/domain/kanban_card.dart';
import 'package:lemontrackai/features/schedule/domain/schedule_event.dart';
import 'package:lemontrackai/features/timeblock/domain/time_block.dart';

import 'fake_repositories.dart';

void main() {
  test('get_day_overview returns ids for events, blocks and due cards', () async {
    final schedule = FakeScheduleRepository()
      ..items.add(ScheduleEvent(
          id: 'e1', title: 'Class', start: DateTime(2026, 12, 16, 9),
          end: DateTime(2026, 12, 16, 10), category: ScheduleCategory.school));
    final blocks = FakeTimeBlockRepository()
      ..items.add(TimeBlock(
          id: 'b1', title: 'Study', start: DateTime(2026, 12, 16, 10),
          end: DateTime(2026, 12, 16, 12)));
    final kanban = FakeKanbanRepository()
      ..items.add(KanbanCard(
          id: 'k1', title: 'Essay', status: KanbanStatus.todo,
          dueDate: DateTime(2026, 12, 16)));

    final result = await GetDayOverviewTool().execute(
      toolContext(schedule: schedule, timeBlocks: blocks, kanban: kanban),
      {'date': '2026-12-16'},
    );

    expect(result.ok, isTrue);
    expect((result.data!['events'] as List).single['id'], 'e1');
    expect((result.data!['time_blocks'] as List).single['id'], 'b1');
    expect((result.data!['cards_due'] as List).single['id'], 'k1');
  });

  test('get_week_stats sums focus minutes per day and event minutes per category', () async {
    final blocks = FakeTimeBlockRepository()
      ..items.add(TimeBlock(
          id: 'b1', title: 'Focus', start: DateTime(2026, 12, 16, 10),
          end: DateTime(2026, 12, 16, 11), isFocus: true))
      ..items.add(TimeBlock(
          id: 'b2', title: 'Admin', start: DateTime(2026, 12, 16, 11),
          end: DateTime(2026, 12, 16, 12)));
    final schedule = FakeScheduleRepository()
      ..items.add(ScheduleEvent(
          id: 'e1', title: 'Work', start: DateTime(2026, 12, 16, 9),
          end: DateTime(2026, 12, 16, 10), category: ScheduleCategory.work));

    final result = await GetWeekStatsTool().execute(
      toolContext(schedule: schedule, timeBlocks: blocks),
      {'start_date': '2026-12-16'},
    );

    expect(result.ok, isTrue);
    final day = (result.data!['days'] as List).first as Map;
    expect(day['focus_minutes'], 60);
    expect(day['block_minutes'], 120);
    expect(result.data!['event_minutes_by_category'], {'work': 60});
  });
}
