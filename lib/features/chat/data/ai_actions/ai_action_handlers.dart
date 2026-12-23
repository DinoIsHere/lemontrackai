import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../providers/repository_providers.dart';
import '../../../assignments/domain/assignment.dart';
import '../../../assignments/presentation/assignment_controller.dart';
import '../../../kanban/domain/kanban_card.dart';
import '../../../kanban/presentation/kanban_controller.dart';
import '../../../schedule/domain/schedule_event.dart';
import '../../../schedule/presentation/schedule_controller.dart';
import '../../../timeblock/domain/time_block.dart';
import '../../../timeblock/presentation/time_block_controller.dart';
import 'ai_action.dart';

/// Result of executing one AI action.
class AiActionResult {
  final bool ok;
  final String message;
  final Object? data;

  const AiActionResult.ok(this.message, {this.data})
      : ok = true;
  const AiActionResult.err(this.message)
      : ok = false,
        data = null;
}

T? _enumByName<T extends Enum>(List<T> values, dynamic raw) {
  if (raw is! String) return null;
  try {
    return T == AssignmentStatus
        ? AssignmentStatus.values.byName(raw) as T
        : T == KanbanStatus
            ? KanbanStatus.values.byName(raw) as T
            : T == ScheduleCategory
                ? ScheduleCategory.values.byName(raw) as T
                : null;
  } catch (_) {
    return null;
  }
}

DateTime? _parseDate(dynamic raw) {
  if (raw is! String) return null;
  return DateTime.tryParse(raw);
}

AiActionResult _badDate(String field, dynamic raw) =>
    AiActionResult.err('Invalid date "$raw" for "$field" — use ISO 8601');

/// Executes one `apply_action` against the app's repositories and
/// invalidates the affected screen providers after mutations.
Future<AiActionResult> executeAiAction(Ref ref, AiAction action) async {
  switch (action.action) {
    case 'create_assignment':
    case 'update_assignment':
    case 'delete_assignment':
    case 'list_assignments':
      return _execAssignment(ref, action);
    case 'create_event':
    case 'update_event':
    case 'delete_event':
    case 'list_events':
      return _execEvent(ref, action);
    case 'create_card':
    case 'update_card':
    case 'move_card':
    case 'delete_card':
    case 'list_cards':
      return _execCard(ref, action);
    case 'create_block':
    case 'update_block':
    case 'delete_block':
    case 'list_blocks':
      return _execBlock(ref, action);
    default:
      return AiActionResult.err('Unknown action "${action.action}"');
  }
}

void _invalidate(Ref ref, _Domain domain) {
  switch (domain) {
    case _Domain.assignments:
      ref.invalidate(assignmentControllerProvider);
    case _Domain.schedule:
      ref.invalidate(scheduleControllerProvider);
    case _Domain.kanban:
      ref.invalidate(kanbanControllerProvider);
    case _Domain.timeBlocks:
      ref.invalidate(timeBlockControllerProvider);
  }
}

enum _Domain { assignments, schedule, kanban, timeBlocks }

// ---------- assignments ----------

Future<AiActionResult> _execAssignment(Ref ref, AiAction action) async {
  final repo = ref.read(assignmentRepositoryProvider);
  // Mutations go through the link service so the linked schedule event and
  // kanban card projections stay in sync, exactly like the app's own UI path.
  final links = ref.read(assignmentLinkServiceProvider);
  final a = action.args;
  switch (action.action) {
    case 'create_assignment':
      final due = _parseDate(a['dueDate']);
      if (due == null) return _badDate('dueDate', a['dueDate']);
      final status = _enumByName(AssignmentStatus.values, a['status']);
      if (a['status'] != null && status == null) {
        return AiActionResult.err('Invalid status "${a['status']}"');
      }
      final reminderMinutes = a['reminderOffsetMinutes'];
      final created = await links.createAssignment(Assignment(
        id: '',
        title: a['title'] as String,
        subject: a['subject'] as String,
        notes: a['notes'] as String?,
        dueDate: due,
        status: status ?? AssignmentStatus.pending,
        reminderOffset: reminderMinutes is num
            ? Duration(minutes: reminderMinutes.toInt())
            : const Duration(days: 1),
      ));
      _invalidate(ref, _Domain.assignments);
      _invalidate(ref, _Domain.schedule);
      _invalidate(ref, _Domain.kanban);
      return AiActionResult.ok('Created assignment "${created.title}" due '
          '${created.dueDate.toIso8601String()}', data: {'id': created.id});
    case 'update_assignment':
      final all = await repo.getAllAssignments();
      final existing = _byId(all, a['id']);
      if (existing == null) {
        return AiActionResult.err('No assignment with id "${a['id']}"');
      }
      final due = a['dueDate'] == null ? existing.dueDate : _parseDate(a['dueDate']);
      if (a['dueDate'] != null && due == null) return _badDate('dueDate', a['dueDate']);
      final status = a['status'] == null
          ? existing.status
          : _enumByName(AssignmentStatus.values, a['status']);
      if (a['status'] != null && status == null) {
        return AiActionResult.err('Invalid status "${a['status']}"');
      }
      final reminderMinutes = a['reminderOffsetMinutes'];
      var updated = existing.copyWith(
        title: a['title'] as String?,
        subject: a['subject'] as String?,
        dueDate: due,
        status: status,
        reminderOffset: reminderMinutes is num
            ? Duration(minutes: reminderMinutes.toInt())
            : null,
      );
      // copyWith's notes param uses an _unset sentinel: passing null wipes
      // notes, so only touch notes when the model actually provided it.
      if (a.containsKey('notes')) {
        updated = updated.copyWith(notes: a['notes'] as String?);
      }
      await links.updateAssignment(updated);
      _invalidate(ref, _Domain.assignments);
      _invalidate(ref, _Domain.schedule);
      _invalidate(ref, _Domain.kanban);
      return AiActionResult.ok('Updated assignment "${updated.title}"');
    case 'delete_assignment':
      final all = await repo.getAllAssignments();
      final existing = _byId(all, a['id']);
      if (existing == null) {
        return AiActionResult.err('No assignment with id "${a['id']}"');
      }
      await links.deleteAssignment(existing.id);
      _invalidate(ref, _Domain.assignments);
      _invalidate(ref, _Domain.schedule);
      _invalidate(ref, _Domain.kanban);
      return AiActionResult.ok('Deleted assignment "${existing.title}"');
    case 'list_assignments':
      var list = await repo.getAllAssignments();
      if (a['subject'] is String) {
        final needle = (a['subject'] as String).toLowerCase();
        list =
            list.where((x) => x.subject.toLowerCase().contains(needle)).toList();
      }
      final status = a['status'] == null
          ? null
          : _enumByName(AssignmentStatus.values, a['status']);
      if (a['status'] != null && status == null) {
        return AiActionResult.err('Invalid status "${a['status']}"');
      }
      if (status != null) list = list.where((x) => x.status == status).toList();
      final from = a['dueFrom'] == null ? null : _parseDate(a['dueFrom']);
      if (a['dueFrom'] != null && from == null) return _badDate('dueFrom', a['dueFrom']);
      final to = a['dueTo'] == null ? null : _parseDate(a['dueTo']);
      if (a['dueTo'] != null && to == null) return _badDate('dueTo', a['dueTo']);
      if (from != null) {
        list = list.where((x) => !x.dueDate.isBefore(from)).toList();
      }
      if (to != null) {
        list = list.where((x) => !x.dueDate.isAfter(to)).toList();
      }
      return _listResult(
        'assignments',
        list
            .map((x) => {
                  'id': x.id,
                  'title': x.title,
                  'subject': x.subject,
                  'dueDate': x.dueDate.toIso8601String(),
                  'status': x.status.name,
                  if (x.notes != null) 'notes': x.notes,
                })
            .toList(),
      );
  }
  throw UnimplementedError();
}

// ---------- schedule events ----------

Future<AiActionResult> _execEvent(Ref ref, AiAction action) async {
  final repo = ref.read(scheduleRepositoryProvider);
  final a = action.args;
  switch (action.action) {
    case 'create_event':
      final start = _parseDate(a['start']);
      if (start == null) return _badDate('start', a['start']);
      final end = _parseDate(a['end']);
      if (end == null) return _badDate('end', a['end']);
      final category = _enumByName(ScheduleCategory.values, a['category']);
      if (category == null) {
        return AiActionResult.err('Invalid category "${a['category']}"');
      }
      final created = await repo.createEvent(ScheduleEvent(
        id: '',
        title: a['title'] as String,
        start: start,
        end: end,
        category: category,
        description: a['description'] as String?,
      ));
      _invalidate(ref, _Domain.schedule);
      return AiActionResult.ok('Created event "${created.title}"');
    case 'update_event':
      final all = await repo.getAllEvents();
      final existing = _byId(all, a['id']);
      if (existing == null) {
        return AiActionResult.err('No event with id "${a['id']}"');
      }
      final start =
          a['start'] == null ? existing.start : _parseDate(a['start']);
      if (a['start'] != null && start == null) return _badDate('start', a['start']);
      final end = a['end'] == null ? existing.end : _parseDate(a['end']);
      if (a['end'] != null && end == null) return _badDate('end', a['end']);
      final category = a['category'] == null
          ? existing.category
          : _enumByName(ScheduleCategory.values, a['category']);
      if (a['category'] != null && category == null) {
        return AiActionResult.err('Invalid category "${a['category']}"');
      }
      await repo.updateEvent(existing.copyWith(
        title: a['title'] as String?,
        start: start,
        end: end,
        category: category,
        description: a['description'] as String?,
      ));
      _invalidate(ref, _Domain.schedule);
      return AiActionResult.ok('Updated event "${existing.title}"');
    case 'delete_event':
      final all = await repo.getAllEvents();
      final existing = _byId(all, a['id']);
      if (existing == null) {
        return AiActionResult.err('No event with id "${a['id']}"');
      }
      await repo.deleteEvent(existing.id);
      _invalidate(ref, _Domain.schedule);
      return AiActionResult.ok('Deleted event "${existing.title}"');
    case 'list_events':
      final from = _parseDate(a['from']);
      if (from == null) return _badDate('from', a['from']);
      final to = _parseDate(a['to']);
      if (to == null) return _badDate('to', a['to']);
      final events = await repo.getEventsForRange(from, to);
      return _listResult(
        'events',
        events
            .map((x) => {
                  'id': x.id,
                  'title': x.title,
                  'start': x.start.toIso8601String(),
                  'end': x.end.toIso8601String(),
                  'category': x.category.name,
                  if (x.description != null) 'description': x.description,
                })
            .toList(),
      );
  }
  throw UnimplementedError();
}

// ---------- kanban cards ----------

Future<AiActionResult> _execCard(Ref ref, AiAction action) async {
  final repo = ref.read(kanbanRepositoryProvider);
  final a = action.args;
  switch (action.action) {
    case 'create_card':
      if (a['status'] != null && _enumByName(KanbanStatus.values, a['status']) == null) {
        return AiActionResult.err('Invalid status "${a['status']}"');
      }
      final status = a['status'] == null
          ? KanbanStatus.todo
          : _enumByName(KanbanStatus.values, a['status'])!;
      DateTime? due;
      if (a['dueDate'] != null) {
        due = _parseDate(a['dueDate']);
        if (due == null) return _badDate('dueDate', a['dueDate']);
      }
      final created = await repo.createCard(KanbanCard(
        id: '',
        title: a['title'] as String,
        description: a['description'] as String?,
        status: status,
        dueDate: due,
      ));
      _invalidate(ref, _Domain.kanban);
      return AiActionResult.ok('Created card "${created.title}"',
          data: {'id': created.id});
    case 'update_card':
      final all = await repo.getAllCards();
      final existing = _byId(all, a['id']);
      if (existing == null) {
        return AiActionResult.err('No card with id "${a['id']}"');
      }
      final status = a['status'] == null
          ? existing.status
          : _enumByName(KanbanStatus.values, a['status']);
      if (a['status'] != null && status == null) {
        return AiActionResult.err('Invalid status "${a['status']}"');
      }
      DateTime? due;
      if (a['dueDate'] != null) {
        due = _parseDate(a['dueDate']);
        if (due == null) return _badDate('dueDate', a['dueDate']);
      }
      await repo.updateCard(existing.copyWith(
        title: a['title'] as String?,
        description: a['description'] as String?,
        status: status,
        dueDate: due,
      ));
      _invalidate(ref, _Domain.kanban);
      return AiActionResult.ok('Updated card "${existing.title}"');
    case 'move_card':
      final all = await repo.getAllCards();
      final existing = _byId(all, a['id']);
      if (existing == null) {
        return AiActionResult.err('No card with id "${a['id']}"');
      }
      final status = _enumByName(KanbanStatus.values, a['status']);
      if (status == null) {
        return AiActionResult.err('Invalid status "${a['status']}"');
      }
      await repo.moveCard(existing.id, status, existing.order);
      _invalidate(ref, _Domain.kanban);
      return AiActionResult.ok('Moved card "${existing.title}" to $status');
    case 'delete_card':
      final all = await repo.getAllCards();
      final existing = _byId(all, a['id']);
      if (existing == null) {
        return AiActionResult.err('No card with id "${a['id']}"');
      }
      await repo.deleteCard(existing.id);
      _invalidate(ref, _Domain.kanban);
      return AiActionResult.ok('Deleted card "${existing.title}"');
    case 'list_cards':
      var cards = await repo.getAllCards();
      if (a['status'] != null) {
        final status = _enumByName(KanbanStatus.values, a['status']);
        if (status == null) {
          return AiActionResult.err('Invalid status "${a['status']}"');
        }
        cards = cards.where((x) => x.status == status).toList();
      }
      return _listResult(
        'cards',
        cards
            .map((x) => {
                  'id': x.id,
                  'title': x.title,
                  'status': x.status.name,
                  if (x.dueDate != null) 'dueDate': x.dueDate!.toIso8601String(),
                  if (x.description != null) 'description': x.description,
                })
            .toList(),
      );
  }
  throw UnimplementedError();
}

// ---------- time blocks ----------

Future<AiActionResult> _execBlock(Ref ref, AiAction action) async {
  final repo = ref.read(timeBlockRepositoryProvider);
  final a = action.args;
  switch (action.action) {
    case 'create_block':
      final start = _parseDate(a['start']);
      if (start == null) return _badDate('start', a['start']);
      final end = _parseDate(a['end']);
      if (end == null) return _badDate('end', a['end']);
      final created = await repo.createBlock(TimeBlock(
        id: '',
        title: a['title'] as String,
        start: start,
        end: end,
        description: a['description'] as String?,
        isFocus: a['isFocus'] == true,
      ));
      _invalidate(ref, _Domain.timeBlocks);
      return AiActionResult.ok('Created time block "${created.title}"');
    case 'update_block':
      final all = await repo.getAllBlocks();
      final existing = _byId(all, a['id']);
      if (existing == null) {
        return AiActionResult.err('No time block with id "${a['id']}"');
      }
      final start =
          a['start'] == null ? existing.start : _parseDate(a['start']);
      if (a['start'] != null && start == null) return _badDate('start', a['start']);
      final end = a['end'] == null ? existing.end : _parseDate(a['end']);
      if (a['end'] != null && end == null) return _badDate('end', a['end']);
      await repo.updateBlock(existing.copyWith(
        title: a['title'] as String?,
        start: start,
        end: end,
        description: a['description'] as String?,
        isFocus: a['isFocus'] is bool ? a['isFocus'] as bool : existing.isFocus,
      ));
      _invalidate(ref, _Domain.timeBlocks);
      return AiActionResult.ok('Updated time block "${existing.title}"');
    case 'delete_block':
      final all = await repo.getAllBlocks();
      final existing = _byId(all, a['id']);
      if (existing == null) {
        return AiActionResult.err('No time block with id "${a['id']}"');
      }
      await repo.deleteBlock(existing.id);
      _invalidate(ref, _Domain.timeBlocks);
      return AiActionResult.ok('Deleted time block "${existing.title}"');
    case 'list_blocks':
      final from = a['from'] == null ? null : _parseDate(a['from']);
      if (a['from'] != null && from == null) return _badDate('from', a['from']);
      final to = a['to'] == null ? null : _parseDate(a['to']);
      if (a['to'] != null && to == null) return _badDate('to', a['to']);
      var blocks = from != null && to != null
          ? await repo.getBlocksForRange(from, to)
          : await repo.getAllBlocks();
      return _listResult(
        'time blocks',
        blocks
            .map((x) => {
                  'id': x.id,
                  'title': x.title,
                  'start': x.start.toIso8601String(),
                  'end': x.end.toIso8601String(),
                  if (x.description != null) 'description': x.description,
                  'isFocus': x.isFocus,
                })
            .toList(),
      );
  }
  throw UnimplementedError();
}

// ---------- helpers ----------

T? _byId<T extends Object>(Iterable<T> items, dynamic id) {
  if (id is! String) return null;
  for (final item in items) {
    final itemId = switch (item) {
      Assignment x => x.id,
      ScheduleEvent x => x.id,
      KanbanCard x => x.id,
      TimeBlock x => x.id,
      _ => null,
    };
    if (itemId == id) return item;
  }
  return null;
}

AiActionResult _listResult(String kind, List<Map<String, dynamic>> data) {
  return AiActionResult.ok(
    data.isEmpty ? 'No $kind found' : '${data.length} $kind',
    data: data,
  );
}
