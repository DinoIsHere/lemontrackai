import 'package:uuid/uuid.dart';

import '../../../../core/storage/local_store.dart';
import '../../domain/assignment.dart';
import '../assignment_repository.dart';

class LocalAssignmentRepository implements AssignmentRepository {
  final _uuid = const Uuid();

  Future<List<Assignment>> _load() async {
    final data = await LocalStore.getAssignmentsJson();
    final assignments = <Assignment>[];
    for (final m in data) {
      final mm = Map<String, dynamic>.from(m);
      assignments.add(
        Assignment(
          id: mm['id'],
          title: mm['title'],
          subject: mm['subject'] ?? '',
          notes: mm['notes'],
          dueDate: DateTime.parse(mm['dueDate']),
          status: AssignmentStatus.values.firstWhere(
            (s) => s.name == mm['status'],
            orElse: () => AssignmentStatus.pending,
          ),
          reminderOffset: Duration(
            minutes: (mm['reminderOffsetMinutes'] as num?)?.toInt() ?? 1440,
          ),
          linkedEventId: mm['linkedEventId'],
          linkedKanbanCardId: mm['linkedKanbanCardId'],
        ),
      );
    }
    return assignments;
  }

  Future<void> _save(List<Assignment> assignments) async {
    final data = assignments
        .map(
          (a) => {
            'id': a.id,
            'title': a.title,
            'subject': a.subject,
            'notes': a.notes,
            'dueDate': a.dueDate.toIso8601String(),
            'status': a.status.name,
            'reminderOffsetMinutes': a.reminderOffset.inMinutes,
            'linkedEventId': a.linkedEventId,
            'linkedKanbanCardId': a.linkedKanbanCardId,
          },
        )
        .toList();
    await LocalStore.saveAssignmentsJson(data);
  }

  @override
  Future<List<Assignment>> getAllAssignments() async {
    final assignments = await _load();
    assignments.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    return assignments;
  }

  @override
  Future<Assignment> createAssignment(Assignment assignment) async {
    final assignments = await _load();
    final newAssignment = assignment.id.isEmpty
        ? assignment.copyWith(id: _uuid.v4())
        : assignment;
    assignments.add(newAssignment);
    await _save(assignments);
    return newAssignment;
  }

  @override
  Future<Assignment> updateAssignment(Assignment assignment) async {
    final assignments = await _load();
    final idx = assignments.indexWhere((a) => a.id == assignment.id);
    if (idx == -1) {
      assignments.add(assignment);
    } else {
      assignments[idx] = assignment;
    }
    await _save(assignments);
    return assignment;
  }

  @override
  Future<void> deleteAssignment(String id) async {
    final assignments = await _load();
    assignments.removeWhere((a) => a.id == id);
    await _save(assignments);
  }
}
