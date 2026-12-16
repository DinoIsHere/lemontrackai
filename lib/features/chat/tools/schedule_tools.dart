import 'package:uuid/uuid.dart';

import '../../schedule/domain/schedule_event.dart';
import 'args.dart';
import 'assistant_tool.dart';

class CreateEventTool extends AssistantTool {
  const CreateEventTool();

  @override
  String get name => 'create_event';

  @override
  String get description => 'Create a schedule event.';

  @override
  Map<String, dynamic> get parameters => {
        'type': 'object',
        'properties': {
          'title': {'type': 'string'},
          'start': {'type': 'string', 'description': 'ISO-8601 local date-time'},
          'end': {'type': 'string', 'description': 'ISO-8601 local date-time'},
          'category': {
            'type': 'string',
            'enum': ['school', 'work', 'house', 'other'],
          },
          'description': {'type': 'string'},
        },
        'required': ['title', 'start', 'end'],
      };

  @override
  bool get mutatesData => true;

  @override
  Future<ToolResult> execute(ToolContext context, Map<String, dynamic> args) async {
    try {
      final title = requireString(args, 'title');
      final start = requireDate(args, 'start');
      final end = requireDate(args, 'end');
      if (!end.isAfter(start)) {
        return ToolResult.failure('end must be after start');
      }
      final event = ScheduleEvent(
        id: const Uuid().v4(),
        title: title,
        start: start,
        end: end,
        category: enumByName(
          ScheduleCategory.values,
          optionalString(args, 'category'),
          ScheduleCategory.other,
        ),
        description: optionalString(args, 'description'),
      );
      final created = await context.schedule.createEvent(event);
      return ToolResult.success(
        "Created event '${created.title}' ${formatWhen(created.start)} - "
        '${formatWhen(created.end)}',
        {
          'id': created.id,
          'title': created.title,
          'start': created.start.toIso8601String(),
          'end': created.end.toIso8601String(),
          'category': created.category.name,
        },
      );
    } on ToolArgumentException catch (e) {
      return ToolResult.failure(e.message);
    }
  }
}

class UpdateEventTool extends AssistantTool {
  const UpdateEventTool();

  @override
  String get name => 'update_event';

  @override
  String get description => 'Change an existing schedule event by id.';

  @override
  Map<String, dynamic> get parameters => {
        'type': 'object',
        'properties': {
          'id': {'type': 'string'},
          'title': {'type': 'string'},
          'start': {'type': 'string', 'description': 'ISO-8601 local date-time'},
          'end': {'type': 'string', 'description': 'ISO-8601 local date-time'},
          'category': {
            'type': 'string',
            'enum': ['school', 'work', 'house', 'other'],
          },
          'description': {'type': 'string'},
        },
        'required': ['id'],
      };

  @override
  bool get mutatesData => true;

  @override
  Future<ToolResult> execute(ToolContext context, Map<String, dynamic> args) async {
    try {
      final id = requireString(args, 'id');
      final events = await context.schedule.getAllEvents();
      final existing = events.where((e) => e.id == id).firstOrNull;
      if (existing == null) return ToolResult.failure('No event with id "$id"');

      final start = optionalDate(args, 'start') ?? existing.start;
      final end = optionalDate(args, 'end') ?? existing.end;
      if (!end.isAfter(start)) {
        return ToolResult.failure('end must be after start');
      }
      final category = optionalString(args, 'category');
      final updated = existing.copyWith(
        title: optionalString(args, 'title') ?? existing.title,
        start: start,
        end: end,
        category: category == null
            ? existing.category
            : enumByName(ScheduleCategory.values, category, existing.category),
        description:
            optionalString(args, 'description') ?? existing.description,
      );
      await context.schedule.updateEvent(updated);
      return ToolResult.success(
        "Updated event '${updated.title}' ${formatWhen(updated.start)} - "
        '${formatWhen(updated.end)}',
        {'id': updated.id, 'title': updated.title},
      );
    } on ToolArgumentException catch (e) {
      return ToolResult.failure(e.message);
    }
  }
}
