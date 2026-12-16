import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/tools/assistant_tool.dart';
import 'package:lemontrackai/features/chat/tools/tool_registry.dart';

class _EchoTool extends AssistantTool {
  @override
  String get name => 'echo';
  @override
  String get description => 'Echoes its input';
  @override
  Map<String, dynamic> get parameters => {
        'type': 'object',
        'properties': {'value': {'type': 'string'}},
        'required': ['value'],
      };
  @override
  bool get mutatesData => false;
  @override
  Future<ToolResult> execute(ToolContext context, Map<String, dynamic> args) async =>
      ToolResult.success('echoed ${args['value']}', {'value': args['value']});
}

void main() {
  test('ToolResult.toJson carries success data and failure errors', () {
    expect(ToolResult.success('done', {'id': 'a'}).toJson(),
        {'ok': true, 'summary': 'done', 'data': {'id': 'a'}});
    expect(ToolResult.failure('bad id').toJson(),
        {'ok': false, 'error': 'bad id'});
  });

  test('registry looks tools up by name and exposes schemas', () {
    final registry = ToolRegistry([_EchoTool()]);
    expect(registry.byName('echo')!.name, 'echo');
    expect(registry.byName('missing'), isNull);
    expect(registry.schemas.single.parameters['required'], ['value']);
  });

  test('formatWhen prints a sortable local date-time', () {
    expect(formatWhen(DateTime(2026, 12, 16, 9, 5)), '2026-12-16 09:05');
  });
}
