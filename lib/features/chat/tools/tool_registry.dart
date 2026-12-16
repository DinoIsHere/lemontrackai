import 'assistant_tool.dart';

class ToolRegistry {
  ToolRegistry(List<AssistantTool> tools)
      : _byName = {for (final t in tools) t.name: t};

  final Map<String, AssistantTool> _byName;

  List<AssistantTool> get tools => _byName.values.toList(growable: false);
  List<ToolSchema> get schemas => tools.map((t) => t.schema).toList(growable: false);
  AssistantTool? byName(String name) => _byName[name];
}
