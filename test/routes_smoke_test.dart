import 'package:astryx_ui/astryx_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/app.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('every simple route renders under the Astryx theme scope', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(const ProviderScope(child: LemonApp()));
    await tester.pump(const Duration(seconds: 2));

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));

    for (final route in [
      '/schedule',
      '/timeblock',
      '/kanban',
      '/assignments',
      '/settings',
      '/settings/profile',
      '/settings/notifications',
      '/settings/appearance',
      '/settings/skills',
      '/settings/ai-engine',
      '/settings/data',
    ]) {
      navigator.pushNamed(route);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull, reason: 'route $route threw');
      navigator.pop();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }

    // In-tree token assertion (plan Task 2): a pushed route sees the
    // Astryx scope and resolves the Google light background by default.
    navigator.pushNamed('/schedule');
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    final scheduleCtx = tester.element(find.byType(Scaffold).last);
    expect(
      AstryxTheme.of(scheduleCtx).color(AstryxColorToken.backgroundBody),
      const Color(0xFFFFFFFF),
    );

    // Same route under a dark platform resolves the Gemini dark palette.
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pump(const Duration(seconds: 1));
    expect(
      AstryxTheme.of(
        tester.element(find.byType(Scaffold).last),
      ).color(AstryxColorToken.backgroundBody),
      const Color(0xFF131314),
    );
  });

  testWidgets('chat route renders for a thread id', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(const ProviderScope(child: LemonApp()));
    await tester.pump(const Duration(seconds: 2));

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pushNamed('/chat', arguments: 'smoke-thread');
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull, reason: 'route /chat threw');
  });
}
