import '../../../core/utils/date_utils.dart';
import 'assignment.dart';

bool isOverdue(Assignment a, DateTime now) =>
    a.status != AssignmentStatus.done && a.dueDate.isBefore(now);

bool isDueToday(Assignment a, DateTime now) =>
    a.status != AssignmentStatus.done &&
    isSameDay(a.dueDate, now) &&
    !a.dueDate.isBefore(now);

bool isDueThisWeek(Assignment a, DateTime now) {
  if (a.status == AssignmentStatus.done) return false;
  final tomorrow = DateTime(
    now.year,
    now.month,
    now.day,
  ).add(const Duration(days: 1));
  final weekEnd = startOfWeek(now).add(const Duration(days: 7));
  return !a.dueDate.isBefore(tomorrow) && a.dueDate.isBefore(weekEnd);
}

bool isReminderWindow(Assignment a, DateTime now) =>
    a.status != AssignmentStatus.done &&
    !now.isBefore(a.dueDate.subtract(a.reminderOffset));

List<Assignment> upcomingReminders(List<Assignment> all, DateTime now) {
  final list = all.where((a) => isReminderWindow(a, now)).toList()
    ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
  return list;
}

class AssignmentBuckets {
  final List<Assignment> overdue;
  final List<Assignment> today;
  final List<Assignment> thisWeek;
  final List<Assignment> later;
  final List<Assignment> done;

  const AssignmentBuckets({
    this.overdue = const [],
    this.today = const [],
    this.thisWeek = const [],
    this.later = const [],
    this.done = const [],
  });

  bool get isEmpty =>
      overdue.isEmpty &&
      today.isEmpty &&
      thisWeek.isEmpty &&
      later.isEmpty &&
      done.isEmpty;

  factory AssignmentBuckets.from(List<Assignment> all, DateTime now) {
    final overdue = <Assignment>[];
    final today = <Assignment>[];
    final thisWeek = <Assignment>[];
    final later = <Assignment>[];
    final done = <Assignment>[];
    for (final a in all) {
      if (a.status == AssignmentStatus.done) {
        done.add(a);
      } else if (isOverdue(a, now)) {
        overdue.add(a);
      } else if (isDueToday(a, now)) {
        today.add(a);
      } else if (isDueThisWeek(a, now)) {
        thisWeek.add(a);
      } else {
        later.add(a);
      }
    }
    int asc(Assignment a, Assignment b) => a.dueDate.compareTo(b.dueDate);
    overdue.sort(asc);
    today.sort(asc);
    thisWeek.sort(asc);
    later.sort(asc);
    done.sort((a, b) => b.dueDate.compareTo(a.dueDate));
    return AssignmentBuckets(
      overdue: overdue,
      today: today,
      thisWeek: thisWeek,
      later: later,
      done: done,
    );
  }
}

String reminderOffsetLabel(Duration offset) {
  if (offset == Duration.zero) return 'At due';
  if (offset.inMinutes % (24 * 60) == 0) {
    final days = offset.inDays;
    return '$days ${days == 1 ? 'day' : 'days'} before';
  }
  if (offset.inMinutes % 60 == 0) {
    final hours = offset.inHours;
    return '$hours ${hours == 1 ? 'hour' : 'hours'} before';
  }
  return '${offset.inMinutes} min before';
}

String formatDueLabel(Assignment a, DateTime now) {
  if (a.status == AssignmentStatus.done) return 'Completed';
  final due = a.dueDate;
  if (due.isBefore(now)) {
    final when = isSameDay(due, now) ? formatTime(due) : formatDate(due);
    return 'Overdue · $when';
  }
  if (isSameDay(due, now)) return 'Today · ${formatTime(due)}';
  final tomorrow = DateTime(
    now.year,
    now.month,
    now.day,
  ).add(const Duration(days: 1));
  if (isSameDay(due, tomorrow)) return 'Tomorrow · ${formatTime(due)}';
  return '${formatDate(due)} · ${formatTime(due)}';
}
