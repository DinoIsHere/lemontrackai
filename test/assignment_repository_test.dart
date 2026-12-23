import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/assignments/data/local/assignment_repository_local.dart';
import 'package:lemontrackai/features/assignments/domain/assignment.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late LocalAssignmentRepository repo;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    repo = LocalAssignmentRepository();
  });

  test('createAssignment assigns a uuid when id is empty', () async {
    final created = await repo.createAssignment(
      Assignment(
        id: '',
        title: 'Essay',
        subject: 'English',
        dueDate: DateTime(2026, 12, 26, 23, 59),
      ),
    );
    expect(created.id, isNotEmpty);
    final all = await repo.getAllAssignments();
    expect(all.single.id, created.id);
  });

  test('round-trips every field through LocalStore', () async {
    await repo.createAssignment(
      Assignment(
        id: 'a1',
        title: 'Lab report',
        subject: 'Physics',
        notes: 'Chapter 4',
        dueDate: DateTime(2026, 12, 26, 23, 59),
        status: AssignmentStatus.inProgress,
        reminderOffset: const Duration(hours: 2),
        linkedEventId: 'e1',
        linkedKanbanCardId: 'k1',
      ),
    );
    final stored = (await repo.getAllAssignments()).single;
    expect(stored.id, 'a1');
    expect(stored.title, 'Lab report');
    expect(stored.subject, 'Physics');
    expect(stored.notes, 'Chapter 4');
    expect(stored.dueDate, DateTime(2026, 12, 26, 23, 59));
    expect(stored.status, AssignmentStatus.inProgress);
    expect(stored.reminderOffset, const Duration(hours: 2));
    expect(stored.linkedEventId, 'e1');
    expect(stored.linkedKanbanCardId, 'k1');
  });

  test('getAllAssignments sorts by due date ascending', () async {
    await repo.createAssignment(
      Assignment(
        id: 'late',
        title: 'Late',
        subject: 'Math',
        dueDate: DateTime(2027, 1, 5),
      ),
    );
    await repo.createAssignment(
      Assignment(
        id: 'early',
        title: 'Early',
        subject: 'Math',
        dueDate: DateTime(2026, 12, 24),
      ),
    );
    final all = await repo.getAllAssignments();
    expect(all.map((a) => a.id), ['early', 'late']);
  });

  test('updateAssignment replaces existing and upserts unknown', () async {
    await repo.createAssignment(
      Assignment(
        id: 'a1',
        title: 'Old',
        subject: 'Math',
        dueDate: DateTime(2026, 12, 24),
      ),
    );
    await repo.updateAssignment(
      Assignment(
        id: 'a1',
        title: 'New',
        subject: 'Math',
        dueDate: DateTime(2026, 12, 24),
        status: AssignmentStatus.done,
      ),
    );
    await repo.updateAssignment(
      Assignment(
        id: 'a2',
        title: 'Upserted',
        subject: 'Art',
        dueDate: DateTime(2026, 12, 25),
      ),
    );
    final all = await repo.getAllAssignments();
    expect(all.length, 2);
    expect(all.firstWhere((a) => a.id == 'a1').title, 'New');
    expect(
      all.firstWhere((a) => a.id == 'a1').status,
      AssignmentStatus.done,
    );
    expect(all.any((a) => a.id == 'a2'), isTrue);
  });

  test('deleteAssignment removes the record', () async {
    await repo.createAssignment(
      Assignment(
        id: 'a1',
        title: 'Essay',
        subject: 'English',
        dueDate: DateTime(2026, 12, 26),
      ),
    );
    await repo.deleteAssignment('a1');
    expect(await repo.getAllAssignments(), isEmpty);
  });
}
