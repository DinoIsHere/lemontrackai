import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/assignments/domain/assignment.dart';
import 'package:lemontrackai/features/assignments/domain/assignment_reminder.dart';

Assignment _a({
  String id = 'a1',
  String title = 'Math worksheet',
  String subject = 'Math',
  DateTime? dueDate,
  AssignmentStatus status = AssignmentStatus.pending,
  Duration reminderOffset = const Duration(days: 1),
  String? notes,
  String? linkedEventId,
  String? linkedKanbanCardId,
}) {
  return Assignment(
    id: id,
    title: title,
    subject: subject,
    notes: notes,
    dueDate: dueDate ?? DateTime(2026, 12, 24, 23, 59),
    status: status,
    reminderOffset: reminderOffset,
    linkedEventId: linkedEventId,
    linkedKanbanCardId: linkedKanbanCardId,
  );
}

void main() {
  // Thursday 2026-12-24, 10:00 local. Monday of that week is 2026-12-21,
  // week ends 2026-12-28 00:00.
  final now = DateTime(2026, 12, 24, 10);

  group('bucket helpers', () {
    test('a past due date is overdue even when it is today', () {
      final a = _a(dueDate: DateTime(2026, 12, 24, 9));
      expect(isOverdue(a, now), isTrue);
      expect(isDueToday(a, now), isFalse);
    });

    test('a due date later today is due today, not overdue', () {
      final a = _a(dueDate: DateTime(2026, 12, 24, 18));
      expect(isOverdue(a, now), isFalse);
      expect(isDueToday(a, now), isTrue);
      expect(isDueThisWeek(a, now), isFalse);
    });

    test('a due date on Saturday is this week, not today', () {
      final a = _a(dueDate: DateTime(2026, 12, 26, 12));
      expect(isDueToday(a, now), isFalse);
      expect(isDueThisWeek(a, now), isTrue);
    });

    test('a due date next Monday is later, not this week', () {
      final a = _a(dueDate: DateTime(2026, 12, 28, 9));
      expect(isDueThisWeek(a, now), isFalse);
    });

    test('a done assignment is in no bucket', () {
      final a = _a(
        dueDate: DateTime(2026, 12, 20, 9),
        status: AssignmentStatus.done,
      );
      expect(isOverdue(a, now), isFalse);
      expect(isDueToday(a, now), isFalse);
      expect(isDueThisWeek(a, now), isFalse);
      expect(isReminderWindow(a, now), isFalse);
    });

    test('on a Sunday this week bucket is empty (week ends that night)', () {
      final sunday = DateTime(2026, 12, 27, 10);
      final nextMonday = _a(dueDate: DateTime(2026, 12, 28, 9));
      expect(isDueThisWeek(nextMonday, sunday), isFalse);
    });
  });

  group('reminder window', () {
    test('one day before offset opens the window', () {
      final due = DateTime(2026, 12, 25, 10);
      expect(
        isReminderWindow(_a(dueDate: due), DateTime(2026, 12, 24, 9, 59)),
        isFalse,
      );
      expect(
        isReminderWindow(_a(dueDate: due), DateTime(2026, 12, 24, 10)),
        isTrue,
      );
    });

    test('"At due" offset lights up at the due time and stays lit', () {
      final due = DateTime(2026, 12, 24, 10);
      final a = _a(dueDate: due, reminderOffset: Duration.zero);
      expect(isReminderWindow(a, DateTime(2026, 12, 24, 9, 59)), isFalse);
      expect(isReminderWindow(a, DateTime(2026, 12, 24, 10)), isTrue);
      expect(isReminderWindow(a, DateTime(2026, 12, 24, 12)), isTrue);
    });

    test('upcomingReminders are filtered, not done, sorted by due date', () {
      final all = [
        _a(id: 'later', dueDate: DateTime(2026, 12, 26, 9)),
        _a(id: 'soon', dueDate: DateTime(2026, 12, 24, 12)),
        _a(id: 'overdue', dueDate: DateTime(2026, 12, 23, 9)),
        _a(id: 'done', dueDate: DateTime(2026, 12, 24, 8), status: AssignmentStatus.done),
      ];
      // 'later' is due Dec 26 but its 1-day offset only opens on Dec 25.
      final reminders = upcomingReminders(all, now);
      expect(reminders.map((a) => a.id), ['overdue', 'soon']);
    });
  });

  group('AssignmentBuckets.from', () {
    test('splits every assignment into exactly one bucket, sorted by due', () {
      final all = [
        _a(id: 'overdue', dueDate: DateTime(2026, 12, 23, 9)),
        _a(id: 'today', dueDate: DateTime(2026, 12, 24, 20)),
        _a(id: 'week', dueDate: DateTime(2026, 12, 26, 9)),
        _a(id: 'later', dueDate: DateTime(2027, 1, 5, 9)),
        _a(id: 'done', dueDate: DateTime(2026, 12, 21, 9), status: AssignmentStatus.done),
      ];
      final buckets = AssignmentBuckets.from(all, now);
      expect(buckets.overdue.map((a) => a.id), ['overdue']);
      expect(buckets.today.map((a) => a.id), ['today']);
      expect(buckets.thisWeek.map((a) => a.id), ['week']);
      expect(buckets.later.map((a) => a.id), ['later']);
      expect(buckets.done.map((a) => a.id), ['done']);
    });

    test('done bucket sorts most recent due date first', () {
      final all = [
        _a(id: 'old', dueDate: DateTime(2026, 12, 1), status: AssignmentStatus.done),
        _a(id: 'new', dueDate: DateTime(2026, 12, 20), status: AssignmentStatus.done),
      ];
      expect(
        AssignmentBuckets.from(all, now).done.map((a) => a.id),
        ['new', 'old'],
      );
    });
  });

  group('labels', () {
    test('reminderOffsetLabel maps known offsets', () {
      expect(reminderOffsetLabel(Duration.zero), 'At due');
      expect(reminderOffsetLabel(const Duration(hours: 1)), '1 hour before');
      expect(reminderOffsetLabel(const Duration(days: 1)), '1 day before');
      expect(reminderOffsetLabel(const Duration(days: 2)), '2 days before');
      expect(reminderOffsetLabel(const Duration(minutes: 30)), '30 min before');
    });

    test('formatDueLabel covers overdue, today, tomorrow and later', () {
      expect(
        formatDueLabel(_a(dueDate: DateTime(2026, 12, 23, 9)), now),
        startsWith('Overdue'),
      );
      expect(
        formatDueLabel(_a(dueDate: DateTime(2026, 12, 24, 18, 30)), now),
        'Today · 6:30 PM',
      );
      expect(
        formatDueLabel(_a(dueDate: DateTime(2026, 12, 25, 9, 5)), now),
        'Tomorrow · 9:05 AM',
      );
      expect(
        formatDueLabel(_a(dueDate: DateTime(2027, 1, 5, 9)), now),
        'Tue, Jan 5 · 9:00 AM',
      );
      expect(
        formatDueLabel(
          _a(dueDate: DateTime(2026, 12, 24, 9), status: AssignmentStatus.done),
          now,
        ),
        'Completed',
      );
    });
  });

  group('Assignment.copyWith', () {
    test('clears nullable links when null is passed explicitly', () {
      final a = _a(linkedEventId: 'e1', linkedKanbanCardId: 'k1', notes: 'n');
      final cleared = a.copyWith(
        linkedEventId: null,
        linkedKanbanCardId: null,
        notes: null,
      );
      expect(cleared.linkedEventId, isNull);
      expect(cleared.linkedKanbanCardId, isNull);
      expect(cleared.notes, isNull);
    });

    test('keeps existing nullable values when omitted', () {
      final a = _a(linkedEventId: 'e1', linkedKanbanCardId: 'k1', notes: 'n');
      final same = a.copyWith(title: 'New title');
      expect(same.linkedEventId, 'e1');
      expect(same.linkedKanbanCardId, 'k1');
      expect(same.notes, 'n');
      expect(same.title, 'New title');
    });
  });
}
