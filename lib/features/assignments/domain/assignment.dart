enum AssignmentStatus { pending, inProgress, done }

class Assignment {
  static const Object _unset = Object();

  final String id;
  final String title;
  final String subject;
  final String? notes;
  final DateTime dueDate;
  final AssignmentStatus status;
  final Duration reminderOffset;
  final String? linkedEventId;
  final String? linkedKanbanCardId;

  const Assignment({
    required this.id,
    required this.title,
    required this.subject,
    this.notes,
    required this.dueDate,
    this.status = AssignmentStatus.pending,
    this.reminderOffset = const Duration(days: 1),
    this.linkedEventId,
    this.linkedKanbanCardId,
  });

  Assignment copyWith({
    String? id,
    String? title,
    String? subject,
    Object? notes = _unset,
    DateTime? dueDate,
    AssignmentStatus? status,
    Duration? reminderOffset,
    Object? linkedEventId = _unset,
    Object? linkedKanbanCardId = _unset,
  }) {
    return Assignment(
      id: id ?? this.id,
      title: title ?? this.title,
      subject: subject ?? this.subject,
      notes: identical(notes, _unset) ? this.notes : notes as String?,
      dueDate: dueDate ?? this.dueDate,
      status: status ?? this.status,
      reminderOffset: reminderOffset ?? this.reminderOffset,
      linkedEventId: identical(linkedEventId, _unset)
          ? this.linkedEventId
          : linkedEventId as String?,
      linkedKanbanCardId: identical(linkedKanbanCardId, _unset)
          ? this.linkedKanbanCardId
          : linkedKanbanCardId as String?,
    );
  }
}
