import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lemontrackai/features/chat/data/ai_actions/ai_action.dart';
import 'package:lemontrackai/features/chat/data/ai_actions/ai_action_handlers.dart';
import 'package:lemontrackai/features/assignments/domain/assignment.dart';
import 'package:lemontrackai/features/kanban/domain/kanban_card.dart';
import 'package:lemontrackai/providers/repository_providers.dart';

/// Gives tests a real Riverpod Ref from the container.
final refProvider = Provider<Ref>((ref) => ref);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  late ProviderContainer c;
  late Ref ref;

  setUpContainer() {
    c = ProviderContainer();
    ref = c.read(refProvider);
    addTearDown(c.dispose);
  }

  test('create_assignment stores a readable assignment', () async {
    setUpContainer();
    final result = await executeAiAction(
      ref,
      const AiAction('create_assignment', {
        'title': 'Biology lab report',
        'subject': 'Biology',
        'dueDate': '2026-12-30T09:00:00.000',
      }),
    );
    expect(result.ok, isTrue);
    final assignments =
        await c.read(assignmentRepositoryProvider).getAllAssignments();
    expect(assignments, hasLength(1));
    expect(assignments.first.title, 'Biology lab report');
    expect(assignments.first.subject, 'Biology');
  });

  test('update_assignment changes only provided fields', () async {
    setUpContainer();
    final result = await executeAiAction(
      ref,
      const AiAction('create_assignment', {
        'title': 'Original',
        'subject': 'Math',
        'dueDate': '2027-01-15T10:00:00.000',
      }),
    );
    expect(result.ok, isTrue);
    final repo = c.read(assignmentRepositoryProvider);
    final created = (await repo.getAllAssignments()).single;

    final update = await executeAiAction(
      ref,
      AiAction('update_assignment', {'id': created.id, 'title': 'New title'}),
    );
    expect(update.ok, isTrue);
    final updated =
        (await repo.getAllAssignments()).firstWhere((a) => a.id == created.id);
    expect(updated.title, 'New title');
    expect(updated.dueDate, created.dueDate);
    expect(updated.subject, 'Math');
  });

  test('delete nonexistent id returns ok:false', () async {
    setUpContainer();
    final result = await executeAiAction(
      ref,
      const AiAction('delete_assignment', {'id': 'does-not-exist'}),
    );
    expect(result.ok, isFalse);
    expect(result.message, contains('does-not-exist'));
  });

  test('move_card changes card status', () async {
    setUpContainer();
    final repo = c.read(kanbanRepositoryProvider);
    final card = await repo.createCard(const KanbanCard(
      id: '',
      title: 'Essay',
      status: KanbanStatus.todo,
    ));
    final result = await executeAiAction(
      ref,
      AiAction('move_card', {'id': card.id, 'status': 'inProgress'}),
    );
    expect(result.ok, isTrue);
    final moved = (await repo.getAllCards()).firstWhere((k) => k.id == card.id);
    expect(moved.status.name, 'inProgress');
  });

  test('invalid date string returns ok:false with ISO hint', () async {
    setUpContainer();
    final result = await executeAiAction(
      ref,
      const AiAction('create_assignment', {
        'title': 'x',
        'subject': 'y',
        'dueDate': 'next Tuesday',
      }),
    );
    expect(result.ok, isFalse);
    expect(result.message, contains('ISO'));
  });

  test('list_events on empty range returns ok with empty data', () async {
    setUpContainer();
    final result = await executeAiAction(
      ref,
      const AiAction('list_events', {
        'from': '2026-12-01T00:00:00.000',
        'to': '2026-12-07T23:59:59.000',
      }),
    );
    expect(result.ok, isTrue);
    expect(result.data, isEmpty);
  });

  test('update_assignment with only title preserves notes', () async {
    setUpContainer();
    final result = await executeAiAction(
      ref,
      const AiAction('create_assignment', {
        'title': 'Original',
        'subject': 'Math',
        'dueDate': '2027-01-15T10:00:00.000',
        'notes': 'bring lab coat',
      }),
    );
    expect(result.ok, isTrue);
    final repo = c.read(assignmentRepositoryProvider);
    final created = (await repo.getAllAssignments()).single;

    final update = await executeAiAction(
      ref,
      AiAction('update_assignment', {'id': created.id, 'title': 'New title'}),
    );
    expect(update.ok, isTrue);
    final updated =
        (await repo.getAllAssignments()).firstWhere((a) => a.id == created.id);
    expect(updated.title, 'New title');
    expect(updated.notes, 'bring lab coat');
  });

  test('delete_assignment also removes linked event and card', () async {
    setUpContainer();
    // Create via the link service exactly like the app's own controller does,
    // so the linked schedule event + kanban card projections exist.
    final links = c.read(assignmentLinkServiceProvider);
    await links.createAssignment(Assignment(
      id: '',
      title: 'Biology lab report',
      subject: 'Biology',
      dueDate: DateTime.parse('2026-12-30T09:00:00.000'),
    ));
    final eventsBefore = await c.read(scheduleRepositoryProvider).getAllEvents();
    final cardsBefore = await c.read(kanbanRepositoryProvider).getAllCards();
    expect(eventsBefore, hasLength(1));
    expect(cardsBefore, hasLength(1));
    final created = (await c.read(assignmentRepositoryProvider).getAllAssignments()).single;

    final result = await executeAiAction(
      ref,
      AiAction('delete_assignment', {'id': created.id}),
    );
    expect(result.ok, isTrue);
    expect(await c.read(assignmentRepositoryProvider).getAllAssignments(), isEmpty);
    expect(await c.read(scheduleRepositoryProvider).getAllEvents(), isEmpty);
    expect(await c.read(kanbanRepositoryProvider).getAllCards(), isEmpty);
  });
}
