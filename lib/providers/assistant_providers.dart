import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/chat/application/assistant_loop.dart';
import '../features/chat/application/model_reply.dart';
import '../features/chat/data/ai_chat_service.dart';
import '../features/chat/tools/assistant_tool.dart';
import '../features/chat/tools/kanban_tools.dart';
import '../features/chat/tools/read_tools.dart';
import '../features/chat/tools/schedule_tools.dart';
import '../features/chat/tools/time_block_tools.dart';
import '../features/chat/tools/tool_registry.dart';
import 'ai_engine_provider.dart';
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

final modelClientProvider = Provider<ModelClient>(
    (ref) => AIChatService(ref.watch(aiEngineProvider)));

final toolsUnavailableProvider = StateProvider<Set<String>>((ref) => <String>{});

final assistantLoopProvider = Provider<AssistantLoop>((ref) => AssistantLoop(
      ref: ref,
      client: ref.watch(modelClientProvider),
      registry: ref.watch(toolRegistryProvider),
    ));
