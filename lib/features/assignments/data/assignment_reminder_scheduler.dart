import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/assignment.dart';
import '../domain/assignment_reminder.dart';

typedef Clock = DateTime Function();

abstract class AssignmentReminderScheduler {
  Future<void> syncAll(List<Assignment> assignments);
  Future<void> cancelAll();
  Future<void> requestPermission();
}

class ScheduledReminder {
  final int id;
  final String title;
  final String body;
  final DateTime when;
  final String payload;

  const ScheduledReminder({
    required this.id,
    required this.title,
    required this.body,
    required this.when,
    required this.payload,
  });
}

/// Stable 31-bit id for a notification, derived from the assignment id.
int notificationIdFor(String id) {
  var hash = 0x811c9dc5;
  for (final unit in id.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0x7fffffff;
  }
  return hash;
}

/// Reminders that should fire for [assignments] as of [now]: skips completed
/// assignments and reminders whose fire time is already in the past.
List<ScheduledReminder> buildScheduledReminders(
  List<Assignment> assignments,
  DateTime now,
) {
  final reminders = <ScheduledReminder>[];
  for (final a in assignments) {
    if (a.status == AssignmentStatus.done) continue;
    final when = a.dueDate.subtract(a.reminderOffset);
    if (!when.isAfter(now)) continue;
    reminders.add(
      ScheduledReminder(
        id: notificationIdFor(a.id),
        title: 'Assignment reminder',
        body: '${a.title} (${a.subject}) is due ${formatDueLabel(a, now)}',
        when: when,
        payload: a.id,
      ),
    );
  }
  reminders.sort((a, b) => a.when.compareTo(b.when));
  return reminders;
}

class NoopReminderScheduler implements AssignmentReminderScheduler {
  const NoopReminderScheduler();

  @override
  Future<void> syncAll(List<Assignment> assignments) async {}

  @override
  Future<void> cancelAll() async {}

  @override
  Future<void> requestPermission() async {}
}

final assignmentReminderSchedulerProvider =
    Provider<AssignmentReminderScheduler>((ref) {
  return const NoopReminderScheduler();
});
