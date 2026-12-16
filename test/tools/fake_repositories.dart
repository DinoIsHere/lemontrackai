import 'package:lemontrackai/features/chat/tools/assistant_tool.dart';
import 'package:lemontrackai/features/kanban/data/kanban_repository.dart';
import 'package:lemontrackai/features/kanban/domain/kanban_card.dart';
import 'package:lemontrackai/features/schedule/data/schedule_repository.dart';
import 'package:lemontrackai/features/schedule/domain/schedule_event.dart';
import 'package:lemontrackai/features/timeblock/data/time_block_repository.dart';
import 'package:lemontrackai/features/timeblock/domain/time_block.dart';

class FakeScheduleRepository implements ScheduleRepository {
  final items = <ScheduleEvent>[];

  @override
  Future<List<ScheduleEvent>> getAllEvents() async => List.of(items);

  @override
  Future<List<ScheduleEvent>> getEventsForDay(DateTime day) async => items
      .where((e) => _sameDay(e.start, day) || _sameDay(e.end, day))
      .toList();

  @override
  Future<List<ScheduleEvent>> getEventsForRange(DateTime start, DateTime end) async =>
      items.where((e) => e.start.isBefore(end) && e.end.isAfter(start)).toList();

  @override
  Future<ScheduleEvent> createEvent(ScheduleEvent event) async {
    items.add(event);
    return event;
  }

  @override
  Future<ScheduleEvent> updateEvent(ScheduleEvent event) async {
    final index = items.indexWhere((e) => e.id == event.id);
    if (index >= 0) items[index] = event;
    return event;
  }

  @override
  Future<void> deleteEvent(String id) async => items.removeWhere((e) => e.id == id);
}

class FakeTimeBlockRepository implements TimeBlockRepository {
  final items = <TimeBlock>[];

  @override
  Future<List<TimeBlock>> getBlocksForDay(DateTime day) async =>
      items.where((b) => _sameDay(b.start, day) || _sameDay(b.end, day)).toList();

  @override
  Future<List<TimeBlock>> getBlocksForRange(DateTime start, DateTime end) async =>
      items.where((b) => b.start.isBefore(end) && b.end.isAfter(start)).toList();

  @override
  Future<List<TimeBlock>> getAllBlocks() async => List.of(items);

  @override
  Future<TimeBlock> createBlock(TimeBlock block) async {
    items.add(block);
    return block;
  }

  @override
  Future<TimeBlock> updateBlock(TimeBlock block) async {
    final index = items.indexWhere((b) => b.id == block.id);
    if (index >= 0) items[index] = block;
    return block;
  }

  @override
  Future<void> deleteBlock(String id) async => items.removeWhere((b) => b.id == id);
}

class FakeKanbanRepository implements KanbanRepository {
  final items = <KanbanCard>[];

  @override
  Future<List<KanbanCard>> getAllCards() async => List.of(items);

  @override
  Future<List<KanbanCard>> getCardsByStatus(KanbanStatus status) async =>
      items.where((c) => c.status == status).toList();

  @override
  Future<KanbanCard> createCard(KanbanCard card) async {
    items.add(card);
    return card;
  }

  @override
  Future<KanbanCard> updateCard(KanbanCard card) async {
    final index = items.indexWhere((c) => c.id == card.id);
    if (index >= 0) items[index] = card;
    return card;
  }

  @override
  Future<void> deleteCard(String id) async => items.removeWhere((c) => c.id == id);

  @override
  Future<void> moveCard(String id, KanbanStatus status, int order) async {
    final index = items.indexWhere((c) => c.id == id);
    if (index >= 0) {
      items[index] = items[index].copyWith(status: status, order: order);
    }
  }
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

ToolContext toolContext({
  FakeScheduleRepository? schedule,
  FakeTimeBlockRepository? timeBlocks,
  FakeKanbanRepository? kanban,
}) =>
    ToolContext(
      schedule: schedule ?? FakeScheduleRepository(),
      timeBlocks: timeBlocks ?? FakeTimeBlockRepository(),
      kanban: kanban ?? FakeKanbanRepository(),
    );
