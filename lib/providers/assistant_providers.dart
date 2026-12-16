import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/chat/tools/assistant_tool.dart';
import '../features/chat/tools/kanban_tools.dart';
import '../features/chat/tools/read_tools.dart';
import '../features/chat/tools/schedule_tools.dart';
import '../features/chat/tools/time_block_tools.dart';
import '../features/chat/tools/tool_registry.dart';
import 'repository_providers.dart';

final toolContextProvider = Provider<ToolContext>((ref) => ToolContext(
      schedule: ref.watch(scheduleRepositoryProvider),
      timeBlocks: ref.watch(timeBlockRepositoryProvider),
      kanban: ref.watch(kanbanRepositoryProvider),
    ));

final toolRegistryProvider = Provider<ToolRegistry>((ref) => ToolRegistry([
      GetDayOverviewTool(),
      GetWeekStatsTool(),
      CreateEventTool(),
      UpdateEventTool(),
      CreateTimeBlockTool(),
      UpdateTimeBlockTool(),
      CreateCardTool(),
      UpdateCardTool(),
      LinkCardToBlockTool(),
    ]));
