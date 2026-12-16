import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/tools/time_block_tools.dart';
import 'package:lemontrackai/features/timeblock/domain/time_block.dart';

import 'fake_repositories.dart';

void main() {
  test('create_time_block saves a focus block', () async {
    final blocks = FakeTimeBlockRepository();
    final result = await CreateTimeBlockTool().execute(toolContext(timeBlocks: blocks), {
      'title': 'Deep work',
      'start': '2026-12-16T13:00:00',
      'end': '2026-12-16T15:00:00',
      'is_focus': true,
    });

    expect(result.ok, isTrue);
    expect(blocks.items.single.isFocus, isTrue);
    expect(result.data!['id'], blocks.items.single.id);
  });

  test('create_time_block rejects a reversed range', () async {
    final result = await CreateTimeBlockTool().execute(toolContext(), {
      'title': 'x',
      'start': '2026-12-16T15:00:00',
      'end': '2026-12-16T13:00:00',
    });
    expect(result.ok, isFalse);
  });

  test('update_time_block moves and renames a block', () async {
    final blocks = FakeTimeBlockRepository()
      ..items.add(TimeBlock(
          id: 'b1', title: 'Old', start: DateTime(2026, 12, 16, 9),
          end: DateTime(2026, 12, 16, 10)));

    final result = await UpdateTimeBlockTool().execute(toolContext(timeBlocks: blocks),
        {'id': 'b1', 'title': 'New', 'end': '2026-12-16T11:00:00'});

    expect(result.ok, isTrue);
    expect(blocks.items.single.title, 'New');
    expect(blocks.items.single.end, DateTime(2026, 12, 16, 11));
  });

  test('update_time_block fails for an invented id', () async {
    final result = await UpdateTimeBlockTool()
        .execute(toolContext(), {'id': 'missing', 'title': 'x'});
    expect(result.ok, isFalse);
    expect(result.error, contains('missing'));
  });
}
