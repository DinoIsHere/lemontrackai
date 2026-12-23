import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/assignments/data/assignment_reminder_scheduler.dart';
import 'package:lemontrackai/features/assignments/domain/assignment.dart';
import 'package:lemontrackai/features/assignments/presentation/assignment_controller.dart';
import 'package:lemontrackai/features/kanban/domain/kanban_card.dart';
import 'package:lemontrackai/features/kanban/presentation/kanban_controller.dart';
import 'package:lemontrackai/features/schedule/presentation/schedule_controller.dart';
import 'package:lemontrackai/providers/notifications_provider.dart';
import 'package:lemontrackai/providers/repository_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingScheduler implements AssignmentReminderScheduler {
  int syncAllCalls = 0;
  int cancelAllCalls = 0;
  List<Assignment> lastSynced = const [];

  void reset() {
    syncAllCalls = 0;
    cancelAllCalls = 0;
    lastSynced = const [];
  }

  @override
  Future<void> syncAll(List<Assignment> assignments) async {
    syncAllCalls++;
    lastSynced = assignments;
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
  }

  @override
  Future<void> requestPermission() async {}
}

class _ThrowingScheduler implements AssignmentReminderScheduler {
  @override
  Future<void> syncAll(List<Assignment> assignments) async {
    throw Exception('scheduler unavailable');
  }

  @override
  Future<void> cancelAll() async {
    throw Exception('scheduler unavailable');
  }

  @override
  Future<void> requestPermission() async {}
}

void main() {
  final due = DateTime(2026, 12, 26, 23, 59);

  ProviderContainer makeContainer(AssignmentReminderScheduler scheduler) {
    final container = ProviderContainer(
      overrides: [
        assignmentReminderSchedulerProvider.overrideWithValue(scheduler),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('createAssignment stores the assignment and both projections', () async {
    final scheduler = _RecordingScheduler();
    final container = makeContainer(scheduler);
    final controller = container.read(assignmentControllerProvider.notifier);
    await controller.loadAll();

    final created = await controller.createAssignment(
      title: 'Lab report',
      subject: 'Physics',
      dueDate: due,
    );

    expect(created.id, isNotEmpty);
    final stored = (await container.read(assignmentRepositoryProvider).getAllAssignments()).single;
    expect(stored.title, 'Lab report');
    expect(stored.linkedEventId, isNotNull);
    expect(stored.linkedKanbanCardId, isNotNull);

    final cards = await container.read(kanbanRepositoryProvider).getAllCards();
    expect(cards.single.title, 'Lab report');
    final events = await container.read(scheduleRepositoryProvider).getAllEvents();
    expect(events.single.title, 'Lab report');

    final kanbanState = container.read(kanbanControllerProvider);
    await container.read(kanbanControllerProvider.notifier).loadAll();
    expect(container.read(kanbanControllerProvider).valueOrNull, hasLength(1));
    expect(kanbanState, isNotNull);
  });

  test('moving the linked kanban card to done updates the assignment and removes its event', () async {
    final scheduler = _RecordingScheduler();
    final container = makeContainer(scheduler);
    final assignments = container.read(assignmentControllerProvider.notifier);
    await assignments.loadAll();
    final created = await assignments.createAssignment(
      title: 'Lab report',
      subject: 'Physics',
      dueDate: due,
    );

    final kanbanCtrl = container.read(kanbanControllerProvider.notifier);
    await kanbanCtrl.loadAll();
    await kanbanCtrl.moveCard(created.linkedKanbanCardId!, KanbanStatus.done, 0);

    final stored = (await container.read(assignmentRepositoryProvider).getAllAssignments()).single;
    expect(stored.status, AssignmentStatus.done);
    expect(await container.read(scheduleRepositoryProvider).getAllEvents(), isEmpty);
  });

  test('renaming the linked schedule event updates the assignment and card', () async {
    final scheduler = _RecordingScheduler();
    final container = makeContainer(scheduler);
    final assignments = container.read(assignmentControllerProvider.notifier);
    await assignments.loadAll();
    final created = await assignments.createAssignment(
      title: 'Lab report',
      subject: 'Physics',
      dueDate: due,
    );

    final events = await container.read(scheduleRepositoryProvider).getAllEvents();
    final scheduleCtrl = container.read(scheduleControllerProvider.notifier);
    await scheduleCtrl.updateEvent(
      events.single.copyWith(title: 'Renamed via schedule'),
    );

    final stored = (await container.read(assignmentRepositoryProvider).getAllAssignments()).single;
    expect(stored.title, 'Renamed via schedule');
    final card = (await container.read(kanbanRepositoryProvider).getAllCards()).single;
    expect(card.title, 'Renamed via schedule');
    expect(created.linkedEventId, events.single.id);
  });

  test('deleting the linked kanban card keeps the assignment and clears its card link', () async {
    final scheduler = _RecordingScheduler();
    final container = makeContainer(scheduler);
    final assignments = container.read(assignmentControllerProvider.notifier);
    await assignments.loadAll();
    final created = await assignments.createAssignment(
      title: 'Lab report',
      subject: 'Physics',
      dueDate: due,
    );

    final kanbanCtrl = container.read(kanbanControllerProvider.notifier);
    await kanbanCtrl.loadAll();
    await kanbanCtrl.deleteCard(created.linkedKanbanCardId!);

    final stored = (await container.read(assignmentRepositoryProvider).getAllAssignments()).single;
    expect(stored.id, created.id);
    expect(stored.linkedKanbanCardId, isNull);
  });

  test('syncReminders schedules when enabled and cancels when reminders are off', () async {
    final scheduler = _RecordingScheduler();
    final container = makeContainer(scheduler);
    final controller = container.read(assignmentControllerProvider.notifier);
    await controller.loadAll();
    await controller.createAssignment(
      title: 'Lab report',
      subject: 'Physics',
      dueDate: due,
    );

    scheduler.reset();
    await controller.syncReminders();
    expect(scheduler.syncAllCalls, 1);
    expect(scheduler.cancelAllCalls, 0);
    expect(scheduler.lastSynced.single.title, 'Lab report');

    container.read(notificationsProvider.notifier).setReminders(false);
    scheduler.reset();
    await controller.syncReminders();
    expect(scheduler.syncAllCalls, 0);
    expect(scheduler.cancelAllCalls, 1);
  });

  test('a failing scheduler does not hide assignments behind an error', () async {
    final container = makeContainer(_ThrowingScheduler());
    final controller = container.read(assignmentControllerProvider.notifier);
    await controller.loadAll();
    expect(container.read(assignmentControllerProvider).hasValue, isTrue);

    await controller.createAssignment(
      title: 'Lab report',
      subject: 'Physics',
      dueDate: due,
    );
    final state = container.read(assignmentControllerProvider);
    expect(state.hasError, isFalse);
    expect(state.valueOrNull, hasLength(1));
  });

  test('deleteAssignment removes the assignment and its projections', () async {
    final scheduler = _RecordingScheduler();
    final container = makeContainer(scheduler);
    final controller = container.read(assignmentControllerProvider.notifier);
    await controller.loadAll();
    final created = await controller.createAssignment(
      title: 'Lab report',
      subject: 'Physics',
      dueDate: due,
    );

    await controller.deleteAssignment(created.id);

    expect(await container.read(assignmentRepositoryProvider).getAllAssignments(), isEmpty);
    expect(await container.read(kanbanRepositoryProvider).getAllCards(), isEmpty);
    expect(await container.read(scheduleRepositoryProvider).getAllEvents(), isEmpty);
  });
}
