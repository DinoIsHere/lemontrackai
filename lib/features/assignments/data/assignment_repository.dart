import '../domain/assignment.dart';

abstract class AssignmentRepository {
  Future<List<Assignment>> getAllAssignments();
  Future<Assignment> createAssignment(Assignment assignment);
  Future<Assignment> updateAssignment(Assignment assignment);
  Future<void> deleteAssignment(String id);
}
