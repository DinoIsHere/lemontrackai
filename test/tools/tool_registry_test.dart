import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/tools/kanban_tools.dart';
import 'package:lemontrackai/features/chat/tools/read_tools.dart';
import 'package:lemontrackai/features/chat/tools/schedule_tools.dart';
import 'package:lemontrackai/features/chat/tools/time_block_tools.dart';
import 'package:lemontrackai/providers/assistant_providers.dart';

void main() {
  test('default registry exposes the nine v1 tools', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final registry = container.read(toolRegistryProvider);

    expect(registry.tools, hasLength(9));
    expect(registry.byName('get_day_overview'), isA<GetDayOverviewTool>());
    expect(registry.byName('get_week_stats'), isA<GetWeekStatsTool>());
    expect(registry.byName('create_event'), isA<CreateEventTool>());
    expect(registry.byName('update_event'), isA<UpdateEventTool>());
    expect(registry.byName('create_time_block'), isA<CreateTimeBlockTool>());
    expect(registry.byName('update_time_block'), isA<UpdateTimeBlockTool>());
    expect(registry.byName('create_card'), isA<CreateCardTool>());
    expect(registry.byName('update_card'), isA<UpdateCardTool>());
    expect(registry.byName('link_card_to_block'), isA<LinkCardToBlockTool>());
  });
}
