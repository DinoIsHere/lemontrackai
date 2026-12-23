import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/data/ai_actions/ai_action.dart';
import 'package:lemontrackai/features/chat/data/ai_actions/ai_action_handlers.dart';
import 'package:lemontrackai/features/chat/data/ai_actions/ai_tool_loop.dart';

class _FakeGate implements AiConfirmationGate {
  _FakeGate(this.approved);
  final bool approved;
  final List<AiAction> asked = [];

  @override
  Future<bool> confirm(AiAction action) async {
    asked.add(action);
    return approved;
  }
}

class _Recorder {
  final List<List<Map<String, dynamic>>> calls = [];
}

AiAction _action(String name, Map<String, dynamic> args) =>
    AiAction(name, args);

void main() {
  test('no action in response → text returned as-is', () async {
    final rec = _Recorder();
    final loop = AiToolLoop(
      complete: (messages, {required nativeTools}) async {
        rec.calls.add(messages);
        return const AiRawResponse('Here is your overview!');
      },
      execute: (_) => throw StateError('should not execute'),
      gate: _FakeGate(true),
    );
    final text = await loop.run(
      userMessage: 'What is due?',
      history: const [],
      systemPrompt: 'sys',
      nativeTools: true,
    );
    expect(text, 'Here is your overview!');
    expect(rec.calls.single.first['role'], 'system');
    expect(rec.calls.single.last,
        {'role': 'user', 'content': 'What is due?'});
  });

  test('valid non-destructive action executes once, then final text', () async {
    final executed = <AiAction>[];
    var turn = 0;
    final loop = AiToolLoop(
      complete: (messages, {required nativeTools}) async {
        if (turn++ == 0) {
          return AiRawResponse(
            '',
            nativeAction: _action('list_assignments', {}),
          );
        }
        return const AiRawResponse('You have 2 things due.');
      },
      execute: (action) async {
        executed.add(action);
        return const AiActionResult.ok('2 assignments', data: <Object>[]);
      },
      gate: _FakeGate(true),
    );
    final text = await loop.run(
      userMessage: 'what is due?',
      history: const [],
      systemPrompt: 'sys',
      nativeTools: true,
    );
    expect(executed.single.action, 'list_assignments');
    expect(text, 'You have 2 things due.');
  });

  test('malformed JSON gets one repair retry then succeeds', () async {
    var turn = 0;
    final executed = <AiAction>[];
    final loop = AiToolLoop(
      complete: (messages, {required nativeTools}) async {
        final t = turn++;
        if (t == 0) return const AiRawResponse('```json\n{bad json');
        if (t == 1) {
          return AiRawResponse('', nativeAction: _action('list_cards', {}));
        }
        return const AiRawResponse('All moved.');
      },
      execute: (action) async {
        executed.add(action);
        return const AiActionResult.ok('0 cards', data: <Object>[]);
      },
      gate: _FakeGate(true),
    );
    final text = await loop.run(
      userMessage: 'move stuff',
      history: const [],
      systemPrompt: 'sys',
      nativeTools: false,
    );
    expect(executed.single.action, 'list_cards');
    expect(text, 'All moved.');
  });

  test('declined destructive action never executes', () async {
    final gate = _FakeGate(false);
    final loop = AiToolLoop(
      complete: (messages, {required nativeTools}) async {
        if (messages.length == 2) {
          return AiRawResponse(
            '',
            nativeAction: _action('delete_assignment', {'id': 'a1'}),
          );
        }
        return const AiRawResponse('Understood, nothing deleted.');
      },
      execute: (_) => throw StateError('must not run'),
      gate: gate,
    );
    final text = await loop.run(
      userMessage: 'delete it',
      history: const [],
      systemPrompt: 'sys',
      nativeTools: true,
    );
    expect(gate.asked.single.action, 'delete_assignment');
    expect(text, 'Understood, nothing deleted.');
  });

  test('approved destructive action executes', () async {
    final gate = _FakeGate(true);
    final executed = <AiAction>[];
    var turn = 0;
    final loop = AiToolLoop(
      complete: (messages, {required nativeTools}) async {
        if (turn++ == 0) {
          return AiRawResponse(
            '',
            nativeAction: _action('delete_card', {'id': 'c1'}),
          );
        }
        return const AiRawResponse('Deleted.');
      },
      execute: (action) async {
        executed.add(action);
        return const AiActionResult.ok('Deleted card');
      },
      gate: gate,
    );
    final text = await loop.run(
      userMessage: 'delete card',
      history: const [],
      systemPrompt: 'sys',
      nativeTools: true,
    );
    expect(executed, hasLength(1));
    expect(text, 'Deleted.');
  });

  test('loop caps at 5 iterations', () async {
    var completions = 0;
    final executed = <AiAction>[];
    final loop = AiToolLoop(
      complete: (messages, {required nativeTools}) async {
        completions++;
        return AiRawResponse(
          '',
          nativeAction: _action('list_assignments', {}),
        );
      },
      execute: (action) async {
        executed.add(action);
        return const AiActionResult.ok('still here');
      },
      gate: _FakeGate(true),
    );
    final text = await loop.run(
      userMessage: 'loop forever',
      history: const [],
      systemPrompt: 'sys',
      nativeTools: true,
    );
    expect(completions, 5);
    expect(executed.length, 5);
    expect(text, contains('stopped'));
  });

  test('native path sends tool result as role:tool message', () async {
    final rec = _Recorder();
    var turn = 0;
    final loop = AiToolLoop(
      complete: (messages, {required nativeTools}) async {
        rec.calls.add(messages);
        if (turn++ == 0) {
          return AiRawResponse(
            '',
            nativeAction: _action('list_assignments', {}),
            toolCallId: 'call_9',
            rawAssistantMessage: {
              'role': 'assistant',
              'tool_calls': [
                {
                  'id': 'call_9',
                  'function': {
                    'name': 'apply_action',
                    'arguments': jsonEncode({
                      'action': 'list_assignments',
                      'args': {},
                    }),
                  },
                },
              ],
            },
          );
        }
        return const AiRawResponse('done');
      },
      execute: (_) async => const AiActionResult.ok('2 assignments'),
      gate: _FakeGate(true),
    );
    await loop.run(
      userMessage: 'what is due?',
      history: const [],
      systemPrompt: 'sys',
      nativeTools: true,
    );
    final secondCall = rec.calls[1];
    final toolMessages =
        secondCall.where((m) => m['role'] == 'tool').toList();
    expect(toolMessages, hasLength(1));
    expect(toolMessages.single['tool_call_id'], 'call_9');
    expect(toolMessages.single['content'], contains('2 assignments'));
  });

  test('non-native path sends result as user text', () async {
    final rec = _Recorder();
    var turn = 0;
    final loop = AiToolLoop(
      complete: (messages, {required nativeTools}) async {
        rec.calls.add(messages);
        if (turn++ == 0) {
          return const AiRawResponse(
            '```json\n{"action": "list_assignments", "args": {}}\n```',
          );
        }
        return const AiRawResponse('done');
      },
      execute: (_) async => const AiActionResult.ok('2 assignments'),
      gate: _FakeGate(true),
    );
    await loop.run(
      userMessage: 'what is due?',
      history: const [],
      systemPrompt: 'sys',
      nativeTools: false,
    );
    final secondCall = rec.calls[1];
    expect(
      secondCall.where((m) => m['role'] == 'user').last['content'],
      contains('2 assignments'),
    );
    expect(secondCall.where((m) => m['role'] == 'tool'), isEmpty);
  });

  test('native decline appends role:tool message, not user message', () async {
    final rec = _Recorder();
    var turn = 0;
    final loop = AiToolLoop(
      complete: (messages, {required nativeTools}) async {
        rec.calls.add(messages);
        final t = turn++;
        if (t == 0) {
          return AiRawResponse(
            '',
            nativeAction: _action('delete_assignment', {'id': 'a1'}),
            toolCallId: 'call_d',
            rawAssistantMessage: {
              'role': 'assistant',
              'tool_calls': [
                {
                  'id': 'call_d',
                  'function': {
                    'name': 'apply_action',
                    'arguments': jsonEncode(
                        {'action': 'delete_assignment', 'args': {'id': 'a1'}}),
                  },
                },
              ],
            },
          );
        }
        return const AiRawResponse('Understood.');
      },
      execute: (_) => throw StateError('must not run'),
      gate: _FakeGate(false),
    );
    final text = await loop.run(
      userMessage: 'delete it',
      history: const [],
      systemPrompt: 'sys',
      nativeTools: true,
    );
    expect(text, 'Understood.');
    final second = rec.calls[1];
    final toolMsgs = second.where((m) => m['role'] == 'tool').toList();
    expect(toolMsgs, hasLength(1));
    expect(toolMsgs.single['tool_call_id'], 'call_d');
    expect(toolMsgs.single['content'], contains('declined'));
  });

  test('non-native feedback includes list data JSON', () async {
    final rec = _Recorder();
    var turn = 0;
    final loop = AiToolLoop(
      complete: (messages, {required nativeTools}) async {
        rec.calls.add(messages);
        final t = turn++;
        if (t == 0) {
          return const AiRawResponse(
            '```json\n{"action": "list_assignments", "args": {}}\n```',
          );
        }
        return const AiRawResponse('summary');
      },
      execute: (_) async => const AiActionResult.ok('2 assignments', data: [
        {'id': 'a1', 'title': 'Essay'},
      ]),
      gate: _FakeGate(true),
    );
    await loop.run(
      userMessage: 'q',
      history: const [],
      systemPrompt: 'sys',
      nativeTools: false,
    );
    final lastUser = rec.calls[1].where((m) => m['role'] == 'user').last;
    expect(lastUser['content'], contains('"title":"Essay"'));
  });

  test('execute throwing is fed back, turn still completes', () async {
    var turn = 0;
    final loop = AiToolLoop(
      complete: (messages, {required nativeTools}) async {
        final t = turn++;
        if (t == 0) {
          return AiRawResponse(
              '',
              nativeAction: _action('create_assignment', {
                'title': 'x',
                'subject': 'y',
                'dueDate': '2027-01-15T10:00:00.000',
              }));
        }
        return const AiRawResponse('Sorry, could not do that.');
      },
      execute: (action) => throw TypeError(),
      gate: _FakeGate(true),
    );
    final text = await loop.run(
      userMessage: 'do it',
      history: const [],
      systemPrompt: 'sys',
      nativeTools: true,
    );
    expect(text, 'Sorry, could not do that.');
  });

  test('multiple tool calls get one tool message per call id', () async {
    final rec = _Recorder();
    var turn = 0;
    final loop = AiToolLoop(
      complete: (messages, {required nativeTools}) async {
        rec.calls.add(messages);
        final t = turn++;
        if (t == 0) {
          return AiRawResponse(
            '',
            nativeAction: _action('list_assignments', {}),
            toolCallId: 'call_a',
            rawAssistantMessage: {
              'role': 'assistant',
              'tool_calls': [
                {
                  'id': 'call_a',
                  'function': {
                    'name': 'apply_action',
                    'arguments':
                        jsonEncode({'action': 'list_assignments', 'args': {}}),
                  },
                },
                {
                  'id': 'call_b',
                  'function': {
                    'name': 'apply_action',
                    'arguments':
                        jsonEncode({'action': 'list_cards', 'args': {}}),
                  },
                },
              ],
            },
          );
        }
        return const AiRawResponse('done');
      },
      execute: (_) async => const AiActionResult.ok('2 assignments'),
      gate: _FakeGate(true),
    );
    await loop.run(
      userMessage: 'q',
      history: const [],
      systemPrompt: 'sys',
      nativeTools: true,
    );
    final toolMsgs =
        rec.calls[1].where((m) => m['role'] == 'tool').toList();
    expect(toolMsgs.map((m) => m['tool_call_id']).toSet(), {'call_a', 'call_b'});
    expect(toolMsgs.firstWhere((m) => m['tool_call_id'] == 'call_a')['content'],
        contains('2 assignments'));
    expect(toolMsgs.firstWhere((m) => m['tool_call_id'] == 'call_b')['content'],
        contains('Skipped'));
  });
}
