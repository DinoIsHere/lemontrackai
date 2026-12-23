import 'package:astryx_ui/astryx_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/astryx_theme.dart';
import 'providers/theme_provider.dart';
import 'features/assignments/presentation/assignment_controller.dart';
import 'features/assignments/presentation/assignments_screen.dart';
import 'features/chat/presentation/chat_screen.dart';
import 'features/home/presentation/home_screen.dart';
import 'features/kanban/presentation/kanban_board_screen.dart';
import 'features/schedule/presentation/schedule_screen.dart';
import 'features/settings/presentation/settings_screen.dart';
import 'features/settings/presentation/profile_screen.dart';
import 'features/settings/presentation/notifications_screen.dart';
import 'features/settings/presentation/appearance_screen.dart';
import 'features/settings/presentation/skills_screen.dart';
import 'features/settings/presentation/ai_engine_screen.dart';
import 'features/settings/presentation/data_screen.dart';
import 'features/timeblock/presentation/time_block_screen.dart';

class LemonApp extends ConsumerWidget {
  const LemonApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Ensures assignments load at startup and OS reminders are rescheduled.
    ref.listen(assignmentControllerProvider, (_, _) {});
    final themeMode = ref.watch(themeModeProvider);
    final astryxMode = switch (themeMode) {
      ThemeMode.light => AstryxColorMode.light,
      ThemeMode.dark => AstryxColorMode.dark,
      ThemeMode.system => AstryxColorMode.system,
    };
    return AstryxThemeProvider(
      theme: LemonTheme.theme,
      mode: astryxMode,
      child: MaterialApp(
        title: 'Lemon Track',
        debugShowCheckedModeBanner: false,
        themeMode: themeMode,
        theme: LemonTheme.materialLight(),
        darkTheme: LemonTheme.materialDark(),
        initialRoute: '/',
        routes: {
          '/': (_) => const HomeScreen(),
          '/chat': (ctx) {
            final id = ModalRoute.of(ctx)!.settings.arguments as String;
            return ChatScreen(threadId: id);
          },
          '/schedule': (_) => const ScheduleScreen(),
          '/timeblock': (_) => const TimeBlockScreen(),
          '/kanban': (_) => const KanbanBoardScreen(),
          '/assignments': (_) => const AssignmentsScreen(),
          '/settings': (_) => const SettingsScreen(),
          '/settings/profile': (_) => const ProfileScreen(),
          '/settings/notifications': (_) => const NotificationsScreen(),
          '/settings/appearance': (_) => const AppearanceScreen(),
          '/settings/skills': (_) => const SkillsScreen(),
          '/settings/ai-engine': (_) => const AiEngineScreen(),
          '/settings/data': (_) => const DataScreen(),
        },
      ),
    );
  }
}
