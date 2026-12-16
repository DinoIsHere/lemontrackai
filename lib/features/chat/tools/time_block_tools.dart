import 'package:uuid/uuid.dart';

import '../../timeblock/domain/time_block.dart';
import 'args.dart';
import 'assistant_tool.dart';

class CreateTimeBlockTool extends AssistantTool {
  const CreateTimeBlockTool();

  @override
  String get name => 'create_time_block';

  @override
  String get description => 'Create a time block (a planned slot of work).';

  @override
  Map<String, dynamic> get parameters => {
        'type': 'object',
        'properties': {
          'title': {'type': 'string'},
          'start': {'type': 'string', 'description': 'ISO-8601 local date-time'},
          'end': {'type': 'string', 'description': 'ISO-8601 local date-time'},
          'is_focus': {
            'type': 'boolean',
            'description': 'True when this block counts toward the focus goal',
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
      final block = TimeBlock(
        id: const Uuid().v4(),
        title: title,
        start: start,
        end: end,
        isFocus: optionalBool(args, 'is_focus'),
        description: optionalString(args, 'description'),
      );
      final created = await context.timeBlocks.createBlock(block);
      return ToolResult.success(
        "Created time block '${created.title}' ${formatWhen(created.start)} - "
        '${formatWhen(created.end)}',
        {
          'id': created.id,
          'title': created.title,
          'start': created.start.toIso8601String(),
          'end': created.end.toIso8601String(),
          'is_focus': created.isFocus,
        },
      );
    } on ToolArgumentException catch (e) {
      return ToolResult.failure(e.message);
    }
  }
}

class UpdateTimeBlockTool extends AssistantTool {
  const UpdateTimeBlockTool();

  @override
  String get name => 'update_time_block';

  @override
  String get description => 'Change an existing time block by id.';

  @override
  Map<String, dynamic> get parameters => {
        'type': 'object',
        'properties': {
          'id': {'type': 'string'},
          'title': {'type': 'string'},
          'start': {'type': 'string', 'description': 'ISO-8601 local date-time'},
          'end': {'type': 'string', 'description': 'ISO-8601 local date-time'},
          'is_focus': {'type': 'boolean'},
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
      final blocks = await context.timeBlocks.getAllBlocks();
      final existing = blocks.where((b) => b.id == id).firstOrNull;
      if (existing == null) return ToolResult.failure('No time block with id "$id"');

      final start = optionalDate(args, 'start') ?? existing.start;
      final end = optionalDate(args, 'end') ?? existing.end;
      if (!end.isAfter(start)) {
        return ToolResult.failure('end must be after start');
      }
      final updated = existing.copyWith(
        title: optionalString(args, 'title') ?? existing.title,
        start: start,
        end: end,
        description: optionalString(args, 'description') ?? existing.description,
        isFocus: args.containsKey('is_focus')
            ? optionalBool(args, 'is_focus')
            : existing.isFocus,
      );
      await context.timeBlocks.updateBlock(updated);
      return ToolResult.success(
        "Updated time block '${updated.title}' ${formatWhen(updated.start)} - "
        '${formatWhen(updated.end)}',
        {'id': updated.id, 'title': updated.title},
      );
    } on ToolArgumentException catch (e) {
      return ToolResult.failure(e.message);
    }
  }
}
