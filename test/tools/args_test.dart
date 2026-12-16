import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/tools/args.dart';

enum _Color { red, green }

void main() {
  test('requireString trims and rejects empty values', () {
    expect(requireString({'title': '  Study '}, 'title'), 'Study');
    expect(() => requireString({'title': '   '}, 'title'),
        throwsA(isA<ToolArgumentException>()));
    expect(() => requireString({}, 'title'),
        throwsA(predicate((e) => e.toString().contains('title'))));
  });

  test('requireDate parses ISO-8601 and rejects garbage', () {
    expect(requireDate({'start': '2026-12-16T10:00:00'}, 'start'),
        DateTime(2026, 12, 16, 10));
    expect(() => requireDate({'start': 'tomorrow'}, 'start'),
        throwsA(isA<ToolArgumentException>()));
  });

  test('optional helpers fall back instead of throwing', () {
    expect(optionalString({}, 'note'), isNull);
    expect(optionalDate({}, 'due'), isNull);
    expect(optionalBool({'is_focus': true}, 'is_focus'), isTrue);
    expect(optionalBool({}, 'is_focus'), isFalse);
    expect(enumByName(_Color.values, 'green', _Color.red), _Color.green);
    expect(enumByName(_Color.values, 'nope', _Color.red), _Color.red);
  });

  test('dateKey is stable and sortable', () {
    expect(dateKey(DateTime(2026, 1, 5)), '2026-01-05');
  });
}
