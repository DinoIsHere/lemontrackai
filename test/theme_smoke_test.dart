import 'package:astryx_ui/astryx_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/app.dart';
import 'package:lemontrackai/core/theme/astryx_theme.dart';
import 'package:lemontrackai/features/home/presentation/widgets/gradient_text.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('light theme resolves Google light palette', () {
    final theme = LemonTheme.light;

    expect(theme.color(AstryxColorToken.backgroundBody), const Color(0xFFFFFFFF));
    expect(theme.color(AstryxColorToken.accent), const Color(0xFF0B57D0));
    expect(theme.color(AstryxColorToken.textPrimary), const Color(0xFF1F1F1F));
    expect(
      theme.color(AstryxColorToken.textSecondary),
      const Color(0xFF444746),
    );
    expect(theme.mode, AstryxThemeMode.light);
  });

  test('dark theme resolves the Gemini dark palette', () {
    final theme = LemonTheme.dark;

    expect(theme.color(AstryxColorToken.backgroundBody), const Color(0xFF131314));
    expect(
      theme.color(AstryxColorToken.backgroundSurface),
      const Color(0xFF1E1F20),
    );
    expect(theme.color(AstryxColorToken.accent), const Color(0xFFA8C7FA));
    expect(theme.color(AstryxColorToken.textPrimary), const Color(0xFFE3E3E3));
    expect(theme.color(AstryxColorToken.border), const Color(0xFF444746));
    expect(theme.mode, AstryxThemeMode.dark);
  });

  test('both modes keep accent-on contrast distinct', () {
    expect(
      LemonTheme.light.color(AstryxColorToken.onAccent),
      isNot(LemonTheme.light.color(AstryxColorToken.accent)),
    );
    expect(
      LemonTheme.dark.color(AstryxColorToken.onAccent),
      isNot(LemonTheme.dark.color(AstryxColorToken.accent)),
    );
  });

  testWidgets('home renders the gradient greeting (C-1)', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(const ProviderScope(child: LemonApp()));
    await tester.pump(const Duration(seconds: 2));

    expect(find.byType(GradientText), findsOneWidget);
  });

  test('Material themes are Google-styled in both modes', () {
    for (final material in [
      LemonTheme.materialLight(),
      LemonTheme.materialDark(),
    ]) {
      final cardShape = material.cardTheme.shape;
      expect(cardShape, isA<RoundedRectangleBorder>());
      expect(
        (cardShape as RoundedRectangleBorder).borderRadius,
        const BorderRadius.all(Radius.circular(16)),
      );
      final sheetShape = material.bottomSheetTheme.shape;
      expect(sheetShape, isA<RoundedRectangleBorder>());
      expect(
        (sheetShape as RoundedRectangleBorder).borderRadius,
        const BorderRadius.vertical(top: Radius.circular(28)),
      );
      expect(material.bottomSheetTheme.showDragHandle, true);
      expect(material.appBarTheme.backgroundColor, isNotNull);
      expect(material.appBarTheme.elevation, 0);
      expect(material.inputDecorationTheme.filled, isTrue);
      expect(
        material.inputDecorationTheme.border,
        isA<OutlineInputBorder>(),
      );
      final inputBorder =
          material.inputDecorationTheme.border! as OutlineInputBorder;
      expect(
        inputBorder.borderRadius,
        const BorderRadius.all(Radius.circular(12)),
      );
      expect(material.filledButtonTheme.style?.shape?.resolve({}),
          isA<StadiumBorder>());
      expect(material.textTheme.bodyMedium?.fontFamily, contains('Roboto'));
      expect(material.textTheme.titleLarge?.fontFamily, contains('Roboto'));
      expect(material.useMaterial3, isTrue);
    }
  });

  testWidgets('LemonApp boots under the Astryx theme scope', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(const ProviderScope(child: LemonApp()));
    await tester.pump(const Duration(seconds: 2));

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
