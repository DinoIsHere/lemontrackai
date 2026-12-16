import '../tools/assistant_tool.dart';

sealed class ModelReply {
  const ModelReply();
}

class TextModelReply extends ModelReply {
  const TextModelReply(this.text);
  final String text;
}

class ToolCall {
  const ToolCall({required this.id, required this.name, required this.argumentsJson});
  final String id;
  final String name;
  final String argumentsJson;
}

class ToolCallsModelReply extends ModelReply {
  const ToolCallsModelReply({
    required this.calls,
    required this.rawAssistantContent,
    this.text,
  });
  final List<ToolCall> calls;

  /// Provider-shaped assistant content replayed verbatim on the next request.
  final Object rawAssistantContent;
  final String? text;
}

abstract class ModelClient {
  Future<ModelReply> sendWithTools({
    required List<Map<String, dynamic>> messages,
    required List<ToolSchema> tools,
  });
}

class ToolsUnsupportedException implements Exception {
  ToolsUnsupportedException(this.statusCode, this.body);
  final int statusCode;
  final String body;
  @override
  String toString() => 'The model rejected tool definitions ($statusCode)';
}
