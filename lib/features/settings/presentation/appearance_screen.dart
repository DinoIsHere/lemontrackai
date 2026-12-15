import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/theme_provider.dart';

class AppearanceScreen extends ConsumerWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('Appearance'),
      ),
      body: RadioGroup<ThemeMode>(
        groupValue: themeMode,
        onChanged: (v) {
          if (v != null) ref.read(themeModeProvider.notifier).setMode(v);
        },
        child: ListView(
          children: [
            const RadioListTile<ThemeMode>(
              title: Text('System'),
              value: ThemeMode.system,
            ),
            const RadioListTile<ThemeMode>(
              title: Text('Light'),
              value: ThemeMode.light,
            ),
            const RadioListTile<ThemeMode>(
              title: Text('Dark'),
              value: ThemeMode.dark,
            ),
          ],
        ),
      ),
    );
  }
}
