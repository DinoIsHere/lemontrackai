import '../../kanban/data/kanban_repository.dart';
import '../../schedule/data/schedule_repository.dart';
import '../../timeblock/data/time_block_repository.dart';

class ToolResult {
  const ToolResult._({required this.ok, required this.summary, this.data, this.error});

  factory ToolResult.success(String summary, [Map<String, dynamic>? data]) =>
      ToolResult._(ok: true, summary: summary, data: data);
  factory ToolResult.failure(String error) =>
      ToolResult._(ok: false, summary: error, error: error);

  final bool ok;
  final String summary;
  final Map<String, dynamic>? data;
  final String? error;

  Map<String, dynamic> toJson() => ok
      ? {'ok': true, 'summary': summary, if (data != null) 'data': data}
      : {'ok': false, 'error': error};
}

class ToolSchema {
  const ToolSchema({required this.name, required this.description, required this.parameters});
  final String name;
  final String description;
  final Map<String, dynamic> parameters;
}

class ToolContext {
  const ToolContext({required this.schedule, required this.timeBlocks, required this.kanban});
  final ScheduleRepository schedule;
  final TimeBlockRepository timeBlocks;
  final KanbanRepository kanban;
}

abstract class AssistantTool {
  const AssistantTool();
  String get name;
  String get description;
  Map<String, dynamic> get parameters;
  bool get mutatesData;
  Future<ToolResult> execute(ToolContext context, Map<String, dynamic> args);
  ToolSchema get schema =>
      ToolSchema(name: name, description: description, parameters: parameters);
}

String formatWhen(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)} '
    '${_two(d.hour)}:${_two(d.minute)}';

String _two(int n) => n.toString().padLeft(2, '0');
