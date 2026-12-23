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

  group('reverse sync from kanban and schedule', () {
    test('moving the linked card to done marks the assignment done and removes its event', () async {
      await service.createAssignment(draft());
      final card = (await kanban.getAllCards()).single;

      final changed = await service.applyKanbanCardChange(
        card.copyWith(status: KanbanStatus.done),
      );

      expect(changed, isNotNull);
      expect(changed!.status, AssignmentStatus.done);
      expect(changed.linkedEventId, isNull);
      expect(await schedule.getAllEvents(), isEmpty);
      expect((await assignments.getAllAssignments()).single.status, AssignmentStatus.done);
      expect((await kanban.getAllCards()).single.status, KanbanStatus.done);
    });

    test('moving the linked card back to todo un-completes and recreates the event', () async {
      await service.createAssignment(draft());
      var card = (await kanban.getAllCards()).single;
      await service.applyKanbanCardChange(card.copyWith(status: KanbanStatus.done));

      card = (await kanban.getAllCards()).single;
      final changed = await service.applyKanbanCardChange(
        card.copyWith(status: KanbanStatus.todo),
      );

      expect(changed, isNotNull);
      expect(changed!.status, AssignmentStatus.pending);
      final event = (await schedule.getAllEvents()).single;
      expect(changed.linkedEventId, event.id);
      expect((await kanban.getAllCards()).single.linkedEventId, event.id);
    });

    test('editing the card title updates the assignment and its event', () async {
      await service.createAssignment(draft());
      final card = (await kanban.getAllCards()).single;

      final changed = await service.applyKanbanCardChange(
        card.copyWith(title: 'Renamed report'),
      );

      expect(changed!.title, 'Renamed report');
      expect((await assignments.getAllAssignments()).single.title, 'Renamed report');
      expect((await schedule.getAllEvents()).single.title, 'Renamed report');
    });

    test('deleting the linked card clears the card link and keeps the assignment', () async {
      await service.createAssignment(draft());
      final card = (await kanban.getAllCards()).single;

      final changed = await service.applyKanbanCardDeleted(card.id);

      expect(changed, isNotNull);
      expect(changed!.linkedKanbanCardId, isNull);
      expect((await assignments.getAllAssignments()).single.id, 'a1');
    });

    test('editing the linked event updates assignment title and due date and the card', () async {
      await service.createAssignment(draft());
      final event = (await schedule.getAllEvents()).single;
      final newStart = DateTime(2027, 1, 2, 9);

      final changed = await service.applyEventChange(
        event.copyWith(title: 'Moved lab', start: newStart, end: newStart.add(const Duration(hours: 2))),
      );

      expect(changed!.title, 'Moved lab');
      expect(changed.dueDate, newStart);
      final stored = (await assignments.getAllAssignments()).single;
      expect(stored.title, 'Moved lab');
      expect(stored.dueDate, newStart);
      final card = (await kanban.getAllCards()).single;
      expect(card.title, 'Moved lab');
      expect(card.dueDate, newStart);
    });

    test('deleting the linked event clears the event link and card link', () async {
      await service.createAssignment(draft());
      final event = (await schedule.getAllEvents()).single;

      final changed = await service.applyEventDeleted(event.id);

      expect(changed, isNotNull);
      expect(changed!.linkedEventId, isNull);
      expect((await assignments.getAllAssignments()).single.linkedEventId, isNull);
      expect((await kanban.getAllCards()).single.linkedEventId, isNull);
    });

    test('unlinked records return null and change nothing', () async {
      await service.createAssignment(draft());

      expect(
        await service.applyKanbanCardChange(
          const KanbanCard(id: 'other', title: 'Other', status: KanbanStatus.done),
        ),
        isNull,
      );
      expect(await service.applyKanbanCardDeleted('other'), isNull);
      expect(
        await service.applyEventChange(
          ScheduleEvent(
            id: 'other',
            title: 'Other',
            start: DateTime(2027, 1, 1),
            end: DateTime(2027, 1, 1, 1),
            category: ScheduleCategory.other,
          ),
        ),
        isNull,
      );
      expect(await service.applyEventDeleted('other'), isNull);

      final stored = (await assignments.getAllAssignments()).single;
      expect(stored.title, 'Lab report');
      expect(stored.dueDate, due);
      expect(stored.status, AssignmentStatus.pending);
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
