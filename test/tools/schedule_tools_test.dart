import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/tools/schedule_tools.dart';
import 'package:lemontrackai/features/schedule/domain/schedule_event.dart';

import 'fake_repositories.dart';

void main() {
  test('create_event saves an event and returns its id', () async {
    final schedule = FakeScheduleRepository();
    final result = await CreateEventTool().execute(toolContext(schedule: schedule), {
      'title': 'Study',
      'start': '2026-12-16T10:00:00',
      'end': '2026-12-16T11:00:00',
      'category': 'school',
    });

    expect(result.ok, isTrue);
    expect(schedule.items.single.title, 'Study');
    expect(schedule.items.single.category, ScheduleCategory.school);
    expect(result.data!['id'], schedule.items.single.id);
  });

  test('create_event rejects a reversed time range', () async {
    final result = await CreateEventTool().execute(toolContext(), {
      'title': 'Study',
      'start': '2026-12-16T11:00:00',
      'end': '2026-12-16T10:00:00',
    });

    expect(result.ok, isFalse);
    expect(result.error, contains('end'));
  });

  test('update_event changes the named fields of an existing event', () async {
    final schedule = FakeScheduleRepository()
      ..items.add(ScheduleEvent(
          id: 'e1', title: 'Old', start: DateTime(2026, 12, 16, 9),
          end: DateTime(2026, 12, 16, 10), category: ScheduleCategory.other));

    final result = await UpdateEventTool().execute(toolContext(schedule: schedule),
        {'id': 'e1', 'title': 'New', 'start': '2026-12-16T09:30:00'});

    expect(result.ok, isTrue);
    expect(schedule.items.single.title, 'New');
    expect(schedule.items.single.start, DateTime(2026, 12, 16, 9, 30));
    expect(schedule.items.single.end, DateTime(2026, 12, 16, 10));
  });

  test('update_event fails clearly for an invented id', () async {
    final result = await UpdateEventTool()
        .execute(toolContext(), {'id': 'nope', 'title': 'x'});

    expect(result.ok, isFalse);
    expect(result.error, contains('nope'));
  });
}
