import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/assignments/data/assignment_link_service.dart';
import 'package:lemontrackai/features/assignments/data/local/assignment_repository_local.dart';
import 'package:lemontrackai/features/assignments/domain/assignment.dart';
import 'package:lemontrackai/features/kanban/data/local/kanban_repository_local.dart';
import 'package:lemontrackai/features/kanban/domain/kanban_card.dart';
import 'package:lemontrackai/features/schedule/data/local/schedule_repository_local.dart';
import 'package:lemontrackai/features/schedule/domain/schedule_event.dart';
import 'package:lemontrackai/features/timeblock/data/local/time_block_repository_local.dart';
import 'package:lemontrackai/features/timeblock/domain/time_block.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late LocalAssignmentRepository assignments;
  late LocalScheduleRepository schedule;
  late LocalKanbanRepository kanban;
  late LocalTimeBlockRepository timeBlocks;
  late AssignmentLinkService service;

  final due = DateTime(2026, 12, 26, 23, 59);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    assignments = LocalAssignmentRepository();
    schedule = LocalScheduleRepository();
    kanban = LocalKanbanRepository();
    timeBlocks = LocalTimeBlockRepository();
    service = AssignmentLinkService(
      assignments: assignments,
      schedule: schedule,
      kanban: kanban,
      timeBlocks: timeBlocks,
    );
  });

  Assignment draft({String id = 'a1', AssignmentStatus status = AssignmentStatus.pending}) {
    return Assignment(
      id: id,
      title: 'Lab report',
      subject: 'Physics',
      notes: 'Chapter 4',
      dueDate: due,
      status: status,
    );
  }

  group('create and update projections', () {
    test('create makes a school event and a todo card and stores both links', () async {
      final created = await service.createAssignment(draft());

      final events = await schedule.getAllEvents();
      expect(events, hasLength(1));
      expect(events.single.title, 'Lab report');
      expect(events.single.start, due);
      expect(events.single.end, due.add(const Duration(hours: 1)));
      expect(events.single.category, ScheduleCategory.school);
      expect(events.single.description, 'Physics — Chapter 4');

      final cards = await kanban.getAllCards();
      expect(cards, hasLength(1));
      expect(cards.single.title, 'Lab report');
      expect(cards.single.status, KanbanStatus.todo);
      expect(cards.single.dueDate, due);
      expect(cards.single.linkedEventId, events.single.id);

      expect(created.linkedEventId, events.single.id);
      expect(created.linkedKanbanCardId, cards.single.id);
      final stored = (await assignments.getAllAssignments()).single;
      expect(stored.linkedEventId, events.single.id);
      expect(stored.linkedKanbanCardId, cards.single.id);
    });

    test('update propagates title, due date and status to both projections', () async {
      await service.createAssignment(draft());
      final stored = (await assignments.getAllAssignments()).single;
      final newDue = DateTime(2027, 1, 3, 12);

      await service.updateAssignment(
        stored.copyWith(
          title: 'Final report',
          dueDate: newDue,
          status: AssignmentStatus.inProgress,
          notes: null,
        ),
      );

      final event = (await schedule.getAllEvents()).single;
      expect(event.title, 'Final report');
      expect(event.start, newDue);
      expect(event.end, newDue.add(const Duration(hours: 1)));
      expect(event.description, 'Physics');

      final card = (await kanban.getAllCards()).single;
      expect(card.title, 'Final report');
      expect(card.dueDate, newDue);
      expect(card.status, KanbanStatus.inProgress);
    });

    test('marking done deletes the event and keeps the card in Done; un-done recreates the event', () async {
      await service.createAssignment(draft());
      final stored = (await assignments.getAllAssignments()).single;

      final done = await service.updateAssignment(
        stored.copyWith(status: AssignmentStatus.done),
      );
      expect(await schedule.getAllEvents(), isEmpty);
      expect(done.linkedEventId, isNull);
      expect((await kanban.getAllCards()).single.status, KanbanStatus.done);

      final reopened = await service.updateAssignment(
        done.copyWith(status: AssignmentStatus.pending),
      );
      final events = await schedule.getAllEvents();
      expect(events, hasLength(1));
      expect(reopened.linkedEventId, events.single.id);
    });

    test('self-heals when the linked event or card was deleted directly', () async {
      await service.createAssignment(draft());
      final stored = (await assignments.getAllAssignments()).single;

      await schedule.deleteEvent(stored.linkedEventId!);
      await kanban.deleteCard(stored.linkedKanbanCardId!);

      final healed = await service.updateAssignment(stored.copyWith(title: 'Healed'));
      final event = (await schedule.getAllEvents()).single;
      final card = (await kanban.getAllCards()).single;
      expect(event.title, 'Healed');
      expect(card.title, 'Healed');
      expect(healed.linkedEventId, event.id);
      expect(healed.linkedKanbanCardId, card.id);
    });
  });

  group('delete', () {
    test('removes event and card, keeps the time block but clears its link', () async {
      await service.createAssignment(draft());
      final stored = (await assignments.getAllAssignments()).single;
      await timeBlocks.createBlock(
        TimeBlock(
          id: 'b1',
          title: 'Study: Lab report',
          start: DateTime(2026, 12, 26, 19),
          end: DateTime(2026, 12, 26, 21),
          linkedTaskId: stored.linkedKanbanCardId,
          color: Colors.deepPurple,
        ),
      );

      await service.deleteAssignment('a1');

      expect(await assignments.getAllAssignments(), isEmpty);
      expect(await schedule.getAllEvents(), isEmpty);
      expect(await kanban.getAllCards(), isEmpty);
      final block = (await timeBlocks.getAllBlocks()).single;
      expect(block.id, 'b1');
      expect(block.linkedTaskId, isNull);
    });

    test('deleting a missing assignment is a no-op', () async {
      await service.deleteAssignment('missing');
      expect(await assignments.getAllAssignments(), isEmpty);
    });
  });
}
