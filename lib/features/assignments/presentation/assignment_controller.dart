import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/notifications_provider.dart';
import '../../../providers/repository_providers.dart';
import '../../kanban/presentation/kanban_controller.dart';
import '../../schedule/presentation/schedule_controller.dart';
import '../../timeblock/presentation/time_block_controller.dart';
import '../data/assignment_link_service.dart';
import '../data/assignment_reminder_scheduler.dart';
import '../domain/assignment.dart';

final assignmentControllerProvider = StateNotifierProvider<AssignmentController,
    AsyncValue<List<Assignment>>>((ref) {
  return AssignmentController(ref);
});

/// Injectable clock so screens and the Home card can be tested deterministically.
final assignmentClockProvider = Provider<DateTime Function()>((ref) {
  return DateTime.now;
});

class AssignmentController extends StateNotifier<AsyncValue<List<Assignment>>> {
  AssignmentController(this._ref) : super(const AsyncValue.loading()) {
    loadAll();
  }

  final Ref _ref;

  AssignmentLinkService get _links =>
      _ref.read(assignmentLinkServiceProvider);

  Future<void> loadAll() async {
    state = const AsyncValue.loading();
    try {
      await _reload();
    } catch (e, st) {
      if (!mounted) return;
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> _reload() async {
    final list = await _ref.read(assignmentRepositoryProvider).getAllAssignments();
    if (!mounted) return;
    state = AsyncValue.data(list);
    await syncReminders();
  }

  Future<Assignment> createAssignment({
    required String title,
    required String subject,
    String? notes,
    required DateTime dueDate,
    AssignmentStatus status = AssignmentStatus.pending,
    Duration reminderOffset = const Duration(days: 1),
  }) async {
    final draft = Assignment(
      id: '',
      title: title,
      subject: subject,
      notes: notes,
      dueDate: dueDate,
      status: status,
      reminderOffset: reminderOffset,
    );
    final created = await _links.createAssignment(draft);
    await _afterMutation();
    return created;
  }

  Future<Assignment> updateAssignment(Assignment assignment) async {
    final updated = await _links.updateAssignment(assignment);
    await _afterMutation();
    return updated;
  }

  Future<Assignment> setStatus(
    Assignment assignment,
    AssignmentStatus status,
  ) {
    return updateAssignment(assignment.copyWith(status: status));
  }

  Future<void> deleteAssignment(String id) async {
    await _links.deleteAssignment(id);
    await _afterMutation();
  }

  Future<void> syncReminders() async {
    if (!mounted) return;
    final scheduler = _ref.read(assignmentReminderSchedulerProvider);
    final settings = _ref.read(notificationsProvider);
    try {
      if (!settings.pushEnabled || !settings.remindersEnabled) {
        await scheduler.cancelAll();
        return;
      }
      final list =
          state.valueOrNull ??
          await _ref.read(assignmentRepositoryProvider).getAllAssignments();
      await scheduler.syncAll(list);
    } catch (_) {
      // Reminders are best-effort: a notification failure must never hide the
      // assignment list or fail a save.
    }
  }

  Future<void> _afterMutation() async {
    _refreshSiblings();
    await _reload();
  }

  void _refreshSiblings() {
    _ref.invalidate(kanbanControllerProvider);
    _ref.invalidate(scheduleControllerProvider);
    _ref.invalidate(timeBlockControllerProvider);
  }
}
