import 'args.dart';
import 'assistant_tool.dart';

class GetDayOverviewTool extends AssistantTool {
  const GetDayOverviewTool();

  @override
  String get name => 'get_day_overview';

  @override
  String get description =>
      "Read the user's day: schedule events, time blocks and kanban cards due on a date.";

  @override
  Map<String, dynamic> get parameters => {
        'type': 'object',
        'properties': {
          'date': {
            'type': 'string',
            'description': 'ISO-8601 date; defaults to today',
          },
        },
      };

  @override
  bool get mutatesData => false;

  @override
  Future<ToolResult> execute(ToolContext context, Map<String, dynamic> args) async {
    try {
      final raw = optionalString(args, 'date');
      final day = raw == null ? DateTime.now() : requireDate(args, 'date');
      final start = DateTime(day.year, day.month, day.day);
      final events = await context.schedule.getEventsForDay(start);
      final blocks = await context.timeBlocks.getBlocksForDay(start);
      final cards = (await context.kanban.getAllCards()).where((c) {
        final due = c.dueDate;
        return due != null &&
            due.year == start.year &&
            due.month == start.month &&
            due.day == start.day;
      }).toList();

      return ToolResult.success(
        'Read ${events.length} events, ${blocks.length} time blocks and '
        '${cards.length} cards due on ${dateKey(start)}',
        {
          'date': dateKey(start),
          'events': [
            for (final e in events)
              {
                'id': e.id,
                'title': e.title,
                'start': formatWhen(e.start),
                'end': formatWhen(e.end),
                'category': e.category.name,
              },
          ],
          'time_blocks': [
            for (final b in blocks)
              {
                'id': b.id,
                'title': b.title,
                'start': formatWhen(b.start),
                'end': formatWhen(b.end),
                'is_focus': b.isFocus,
                'linked_task_id': b.linkedTaskId,
              },
          ],
          'cards_due': [
            for (final c in cards)
              {'id': c.id, 'title': c.title, 'status': c.status.name},
          ],
        },
      );
    } on ToolArgumentException catch (e) {
      return ToolResult.failure(e.message);
    }
  }
}

class GetWeekStatsTool extends AssistantTool {
  const GetWeekStatsTool();

  @override
  String get name => 'get_week_stats';

  @override
  String get description =>
      'Summarize 7 days from a date: focus minutes, blocked minutes and event minutes per category.';

  @override
  Map<String, dynamic> get parameters => {
        'type': 'object',
        'properties': {
          'start_date': {
            'type': 'string',
            'description': 'ISO-8601 date; defaults to today',
          },
        },
      };

  @override
  bool get mutatesData => false;

  @override
  Future<ToolResult> execute(ToolContext context, Map<String, dynamic> args) async {
    try {
      final raw = optionalString(args, 'start_date');
      final day = raw == null ? DateTime.now() : requireDate(args, 'start_date');
      final start = DateTime(day.year, day.month, day.day);
      final end = start.add(const Duration(days: 7));

      final blocks = await context.timeBlocks.getBlocksForRange(start, end);
      final events = await context.schedule.getEventsForRange(start, end);

      final days = <String, Map<String, int>>{
        for (var i = 0; i < 7; i++)
          dateKey(start.add(Duration(days: i))): {
            'focus_minutes': 0,
            'block_minutes': 0,
          },
      };

      for (final b in blocks) {
        final entry = days[dateKey(b.start)];
        final minutes = b.end.difference(b.start).inMinutes;
        if (entry == null || minutes <= 0) continue;
        entry['block_minutes'] = entry['block_minutes']! + minutes;
        if (b.isFocus) {
          entry['focus_minutes'] = entry['focus_minutes']! + minutes;
        }
      }

      final categoryMinutes = <String, int>{};
      for (final e in events) {
        final minutes = e.end.difference(e.start).inMinutes;
        if (minutes <= 0) continue;
        final key = e.category.name;
        categoryMinutes[key] = (categoryMinutes[key] ?? 0) + minutes;
      }

      final totalFocus =
          days.values.fold<int>(0, (sum, d) => sum + d['focus_minutes']!);
      return ToolResult.success(
        'Focus ${totalFocus ~/ 60}h ${totalFocus % 60}m across ${days.length} days '
        'from ${dateKey(start)}',
        {
          'start': dateKey(start),
          'days': [
            for (final entry in days.entries) {'date': entry.key, ...entry.value},
          ],
          'event_minutes_by_category': categoryMinutes,
        },
      );
    } on ToolArgumentException catch (e) {
      return ToolResult.failure(e.message);
    }
  }
}
