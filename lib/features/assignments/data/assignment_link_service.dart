import '../../kanban/data/kanban_repository.dart';
import '../../kanban/domain/kanban_card.dart';
import '../../schedule/data/schedule_repository.dart';
import '../../schedule/domain/schedule_event.dart';
import '../../timeblock/data/time_block_repository.dart';
import '../../timeblock/domain/time_block.dart';
import '../domain/assignment.dart';
import 'assignment_repository.dart';

KanbanStatus kanbanStatusFor(AssignmentStatus status) => switch (status) {
  AssignmentStatus.pending => KanbanStatus.todo,
  AssignmentStatus.inProgress => KanbanStatus.inProgress,
  AssignmentStatus.done => KanbanStatus.done,
};

AssignmentStatus assignmentStatusFor(KanbanStatus status) => switch (status) {
  KanbanStatus.todo => AssignmentStatus.pending,
  KanbanStatus.inProgress => AssignmentStatus.inProgress,
  KanbanStatus.done => AssignmentStatus.done,
};

/// Owns the linked Schedule event and Kanban card that mirror an [Assignment].
/// The assignment is the source of truth; projections are recreated when
/// missing (self-healing).
class AssignmentLinkService {
  AssignmentLinkService({
    required AssignmentRepository assignments,
    required ScheduleRepository schedule,
    required KanbanRepository kanban,
    required TimeBlockRepository timeBlocks,
  })  : _assignments = assignments,
        _schedule = schedule,
        _kanban = kanban,
        _timeBlocks = timeBlocks;

  final AssignmentRepository _assignments;
  final ScheduleRepository _schedule;
  final KanbanRepository _kanban;
  final TimeBlockRepository _timeBlocks;

  static const _eventDuration = Duration(hours: 1);

  Future<Assignment> createAssignment(Assignment draft) async {
    final saved = await _assignments.createAssignment(draft);
    return updateAssignment(saved);
  }

  Future<Assignment> updateAssignment(Assignment updated) async {
    final existing = await _findAssignment(updated.id);
    final oldEventId = existing?.linkedEventId ?? updated.linkedEventId;
    final oldCardId = existing?.linkedKanbanCardId ?? updated.linkedKanbanCardId;

    final eventId = await _projectEvent(updated, oldEventId);
    final cardId = await _projectCard(updated, oldCardId, eventId);

    final result = updated.copyWith(
      linkedEventId: eventId,
      linkedKanbanCardId: cardId,
    );
    await _assignments.updateAssignment(result);
    return result;
  }

  Future<void> deleteAssignment(String id) async {
    final existing = await _findAssignment(id);
    if (existing == null) return;

    final eventId = existing.linkedEventId;
    if (eventId != null) {
      await _schedule.deleteEvent(eventId);
    }
    final cardId = existing.linkedKanbanCardId;
    if (cardId != null) {
      await _kanban.deleteCard(cardId);
      await _clearTimeBlockLinks(cardId);
    }
    await _assignments.deleteAssignment(id);
  }

  Future<String?> _projectEvent(Assignment a, String? currentEventId) async {
    ScheduleEvent? existing;
    if (currentEventId != null) {
      existing = await _findEvent(currentEventId);
    }
    if (a.status == AssignmentStatus.done) {
      if (currentEventId != null) {
        await _schedule.deleteEvent(currentEventId);
      }
      return null;
    }
    final end = a.dueDate.add(_eventDuration);
    if (existing != null) {
      await _schedule.updateEvent(
        existing.copyWith(
          title: a.title,
          start: a.dueDate,
          end: end,
          category: ScheduleCategory.school,
          description: _eventDescription(a),
        ),
      );
      return existing.id;
    }
    final created = await _schedule.createEvent(
      ScheduleEvent(
        id: '',
        title: a.title,
        start: a.dueDate,
        end: end,
        category: ScheduleCategory.school,
        description: _eventDescription(a),
      ),
    );
    return created.id;
  }

  Future<String?> _projectCard(
    Assignment a,
    String? currentCardId,
    String? eventId,
  ) async {
    final existing = currentCardId == null
        ? null
        : await _findCard(currentCardId);
    if (existing != null) {
      await _kanban.updateCard(
        KanbanCard(
          id: existing.id,
          title: a.title,
          description: _cardDescription(a),
          status: kanbanStatusFor(a.status),
          order: existing.order,
          dueDate: a.dueDate,
          linkedTimeBlockId: existing.linkedTimeBlockId,
          linkedEventId: eventId,
        ),
      );
      return existing.id;
    }
    final created = await _kanban.createCard(
      KanbanCard(
        id: '',
        title: a.title,
        description: _cardDescription(a),
        status: kanbanStatusFor(a.status),
        dueDate: a.dueDate,
        linkedEventId: eventId,
      ),
    );
    return created.id;
  }

  Future<void> _clearTimeBlockLinks(String cardId) async {
    final blocks = await _timeBlocks.getAllBlocks();
    for (final b in blocks) {
      if (b.linkedTaskId != cardId) continue;
      await _timeBlocks.updateBlock(
        TimeBlock(
          id: b.id,
          title: b.title,
          start: b.start,
          end: b.end,
          description: b.description,
          linkedTaskId: null,
          color: b.color,
          isFocus: b.isFocus,
        ),
      );
    }
  }

  String? _eventDescription(Assignment a) {
    final notes = a.notes?.trim() ?? '';
    if (notes.isEmpty) return a.subject;
    return '${a.subject} — $notes';
  }

  String? _cardDescription(Assignment a) {
    final notes = a.notes?.trim() ?? '';
    if (notes.isEmpty) return '[${a.subject}]';
    return '[${a.subject}] $notes';
  }

  Future<Assignment?> applyKanbanCardChange(KanbanCard card) async {
    final match = await _findAssignmentByCardId(card.id);
    if (match == null) return null;

    final newStatus = assignmentStatusFor(card.status);
    final newTitle = card.title;
    final newDue = card.dueDate ?? match.dueDate;
    if (match.status == newStatus &&
        match.title == newTitle &&
        match.dueDate == newDue) {
      return null;
    }
    return updateAssignment(
      match.copyWith(title: newTitle, dueDate: newDue, status: newStatus),
    );
  }

  Future<Assignment?> applyKanbanCardDeleted(String cardId) async {
    final match = await _findAssignmentByCardId(cardId);
    if (match == null) return null;
    final cleared = match.copyWith(linkedKanbanCardId: null);
    await _assignments.updateAssignment(cleared);
    return cleared;
  }

  Future<Assignment?> applyEventChange(ScheduleEvent event) async {
    final match = await _findAssignmentByEventId(event.id);
    if (match == null) return null;
    if (match.title == event.title && match.dueDate == event.start) {
      return null;
    }
    return updateAssignment(
      match.copyWith(title: event.title, dueDate: event.start),
    );
  }

  Future<Assignment?> applyEventDeleted(String eventId) async {
    final match = await _findAssignmentByEventId(eventId);
    if (match == null) return null;
    final cleared = match.copyWith(linkedEventId: null);
    await _assignments.updateAssignment(cleared);
    final cardId = cleared.linkedKanbanCardId;
    if (cardId != null) {
      final card = await _findCard(cardId);
      if (card != null && card.linkedEventId != null) {
        await _kanban.updateCard(
          KanbanCard(
            id: card.id,
            title: card.title,
            description: card.description,
            status: card.status,
            order: card.order,
            dueDate: card.dueDate,
            linkedTimeBlockId: card.linkedTimeBlockId,
            linkedEventId: null,
          ),
        );
      }
    }
    return cleared;
  }

  Future<Assignment?> _findAssignmentByCardId(String cardId) async {
    final all = await _assignments.getAllAssignments();
    for (final a in all) {
      if (a.linkedKanbanCardId == cardId) return a;
    }
    return null;
  }

  Future<Assignment?> _findAssignmentByEventId(String eventId) async {
    final all = await _assignments.getAllAssignments();
    for (final a in all) {
      if (a.linkedEventId == eventId) return a;
    }
    return null;
  }

  Future<Assignment?> _findAssignment(String id) async {
    final all = await _assignments.getAllAssignments();
    for (final a in all) {
      if (a.id == id) return a;
    }
    return null;
  }

  Future<ScheduleEvent?> _findEvent(String id) async {
    final all = await _schedule.getAllEvents();
    for (final e in all) {
      if (e.id == id) return e;
    }
    return null;
  }

  Future<KanbanCard?> _findCard(String id) async {
    final all = await _kanban.getAllCards();
    for (final c in all) {
      if (c.id == id) return c;
    }
    return null;
  }
}
