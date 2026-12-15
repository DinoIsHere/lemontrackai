import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/app.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('every simple route renders under the Astryx theme scope',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(const ProviderScope(child: LemonApp()));
    await tester.pump(const Duration(seconds: 2));

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));

    for (final route in ['/schedule', '/timeblock', '/kanban', '/settings']) {
      navigator.pushNamed(route);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull, reason: 'route $route threw');
      navigator.pop();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }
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
