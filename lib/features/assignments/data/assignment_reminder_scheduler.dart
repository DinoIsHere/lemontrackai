import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/assignment.dart';

abstract class AssignmentReminderScheduler {
  Future<void> syncAll(List<Assignment> assignments);
  Future<void> cancelAll();
  Future<void> requestPermission();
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
