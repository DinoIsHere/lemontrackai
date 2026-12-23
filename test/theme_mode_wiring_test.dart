import 'package:astryx_ui/astryx_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/app.dart';
import 'package:lemontrackai/providers/theme_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Appearance theme mode drives Astryx and MaterialApp', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(const ProviderScope(child: LemonApp()));
    await tester.pump(const Duration(seconds: 2));

    MaterialApp app() => tester.widget<MaterialApp>(find.byType(MaterialApp));
    AstryxThemeData astryx() =>
        AstryxTheme.of(tester.element(find.byType(MaterialApp)));

    expect(app().themeMode, ThemeMode.system);
    expect(app().theme, isNotNull);
    expect(app().darkTheme, isNotNull);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    await container.read(themeModeProvider.notifier).setMode(ThemeMode.light);
    await tester.pump();
    expect(app().themeMode, ThemeMode.light);
    expect(astryx().mode, AstryxThemeMode.light);

    await container.read(themeModeProvider.notifier).setMode(ThemeMode.dark);
    await tester.pump();
    expect(app().themeMode, ThemeMode.dark);
    expect(astryx().mode, AstryxThemeMode.dark);
  });
}
