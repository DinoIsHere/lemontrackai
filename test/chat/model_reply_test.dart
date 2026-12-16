import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/application/model_reply.dart';

void main() {
  test('ToolCallsModelReply is a ModelReply carrying calls and raw content', () {
    final reply = ToolCallsModelReply(
      calls: [const ToolCall(id: 'c1', name: 'create_event', argumentsJson: '{}')],
      rawAssistantContent: const [
        {'id': 'c1'}
      ],
      text: 'On it',
    );
    expect(reply, isA<ModelReply>());
    expect(reply.calls.single.name, 'create_event');
    expect(reply.text, 'On it');
  });
}
