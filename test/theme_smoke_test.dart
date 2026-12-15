import 'package:astryx_ui/astryx_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/app.dart';
import 'package:lemontrackai/core/theme/astryx_theme.dart';
import 'package:lemontrackai/features/home/presentation/widgets/gradient_text.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('gemini theme resolves Astryx tokens to Gemini dark palette', () {
    final theme = GeminiTheme.dark;

    expect(
      theme.color(AstryxColorToken.backgroundBody),
      const Color(0xFF131314),
    );
    expect(
      theme.color(AstryxColorToken.backgroundSurface),
      const Color(0xFF1e1f20),
    );
    expect(
      theme.color(AstryxColorToken.backgroundCard),
      const Color(0xFF282a2c),
    );
    expect(theme.color(AstryxColorToken.accent), const Color(0xFFa8c7fa));
    expect(theme.color(AstryxColorToken.textPrimary), const Color(0xFFe3e3e3));
    expect(
      theme.color(AstryxColorToken.textSecondary),
      const Color(0xFFc4c7c5),
    );
    expect(theme.color(AstryxColorToken.border), const Color(0xFF444746));
    expect(theme.mode, AstryxThemeMode.dark);
  });

  testWidgets('home renders the gradient greeting (C-1)', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(const ProviderScope(child: LemonApp()));
    await tester.pump(const Duration(seconds: 2));

    expect(find.byType(GradientText), findsOneWidget);
  });

  test(
    'Material fallback theme snaps cards/lists to Gemini tokens (I-1/I-2)',
    () {
      final material = GeminiTheme.materialDark();
      final cardShape = material.cardTheme.shape;
      expect(cardShape, isA<RoundedRectangleBorder>());
      expect(
        (cardShape as RoundedRectangleBorder).borderRadius,
        const BorderRadius.all(Radius.circular(24)),
      );
    },
  );

  test('editor sheets get the 28px Gemini chrome via bottomSheetTheme (Task 5)', () {
    final material = GeminiTheme.materialDark();
    final shape = material.bottomSheetTheme.shape;
    expect(shape, isA<RoundedRectangleBorder>());
    expect(
      (shape as RoundedRectangleBorder).borderRadius,
      const BorderRadius.vertical(top: Radius.circular(28)),
    );
    expect(material.bottomSheetTheme.showDragHandle, true);
  });

  testWidgets('LemonApp boots under the Astryx theme scope', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(const ProviderScope(child: LemonApp()));
    await tester.pump(const Duration(seconds: 2));

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
