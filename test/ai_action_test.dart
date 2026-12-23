import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/data/ai_actions/ai_action.dart';

void main() {
  group('parseActionFromToolCall', () {
    test('parses valid tool_call with JSON string arguments', () {
      final message = {
        'role': 'assistant',
        'content': null,
        'tool_calls': [
          {
            'id': 'call_1',
            'type': 'function',
            'function': {
              'name': 'apply_action',
              'arguments': jsonEncode({
                'action': 'create_assignment',
                'args': {
                  'title': 'Biology lab report',
                  'subject': 'Biology',
                  'dueDate': '2026-12-30T09:00:00.000',
                },
              }),
            },
          },
        ],
      };
      final parsed = parseActionFromToolCall(message);
      expect(parsed.ok, isTrue);
      expect(parsed.action!.action, 'create_assignment');
      expect(parsed.action!.args['title'], 'Biology lab report');
      expect(parsed.action!.args['dueDate'], '2026-12-30T09:00:00.000');
    });

    test('rejects non-apply_action tool name', () {
      final message = {
        'tool_calls': [
          {
            'id': 'call_2',
            'function': {'name': 'other_tool', 'arguments': '{}'},
          },
        ],
      };
      final parsed = parseActionFromToolCall(message);
      expect(parsed.ok, isFalse);
 expect(parsed.action, isNull);
    });

    test('errors on malformed arguments JSON', () {
      final message = {
        'tool_calls': [
          {
            'id': 'call_3',
            'function': {'name': 'apply_action', 'arguments': '{not json'},
          },
        ],
      };
      final parsed = parseActionFromToolCall(message);
      expect(parsed.ok, isFalse);
      expect(parsed.error, isNotNull);
    });
  });

  group('parseActionFromText', () {
    test('parses fenced json block from surrounding prose', () {
      const text = 'Sure! Here is what I will do:\n'
          '```json\n'
          '{"action": "delete_card", "args": {"id": "x"}}\n'
          '```\n'
          'Let me know.';
      final parsed = parseActionFromText(text);
      expect(parsed.ok, isTrue);
      expect(parsed.action!.action, 'delete_card');
      expect(parsed.action!.args['id'], 'x');
    });

    test('parses whole-text JSON object', () {
      const text = '{"action": "list_assignments", "args": {}}';
      final parsed = parseActionFromText(text);
      expect(parsed.ok, isTrue);
      expect(parsed.action!.action, 'list_assignments');
    });

    test('returns error for prose without any JSON', () {
      final parsed = parseActionFromText('I cannot do that.');
      expect(parsed.ok, isFalse);
      expect(parsed.action, isNull);
    });
  });

  group('catalog and validation', () {
    test('destructive flags are exactly the four deletes', () {
      final destructive = aiActionCatalog.entries
          .where((e) => e.value.destructive)
          .map((e) => e.key)
          .toSet();
      expect(
        destructive,
        {'delete_assignment', 'delete_event', 'delete_card', 'delete_block'},
      );
      expect(isDestructive('delete_card'), isTrue);
      expect(isDestructive('create_card'), isFalse);
      expect(isDestructive('nope'), isFalse);
    });

    test('catalog has exactly 17 actions', () {
      expect(aiActionCatalog.length, 17);
    });

    test('validateAiAction flags missing required args', () {
      expect(
        validateAiAction(const AiAction('create_assignment', {
          'title': 'x',
          'subject': 'y',
        })),
        isNotNull,
      );
      expect(
        validateAiAction(const AiAction('create_assignment', {
          'title': 'x',
          'subject': 'y',
          'dueDate': '2026-12-30T09:00:00.000',
        })),
        isNull,
      );
      expect(validateAiAction(const AiAction('nope', {})), isNotNull);
    });
  });
}
