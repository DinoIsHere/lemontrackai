import 'package:astryx_ui/astryx_ui.dart';
import 'package:flutter/material.dart';

/// The LemonTrack Gemini-look Astryx theme.
///
/// Extends Astryx's `neutral` preset and overrides tokens to the Gemini app
/// dark palette (see docs/superpowers/specs/2026-12-15-astryx-ui-design.md).
class GeminiTheme {
  GeminiTheme._();

  /// The Astryx theme definition (unresolved, mode-agnostic).
  static final AstryxDefinedTheme theme = defineTheme(
    AstryxDefineThemeInput(
      name: 'lemontrackai-gemini',
      extendsTheme: neutralTheme,
      tokens: <String, AstryxTokenValue>{
        // Gemini accent (direct token override — the color-scale engine would
        // re-derive a shifted blue from the AstryxColorScaleConfig).
        '--color-accent': const AstryxTokenValue('#a8c7fa'),
        '--color-on-accent': const AstryxTokenValue('#062e6f'),
        // Gemini dark surfaces.
        '--color-background-body': const AstryxTokenValue('#131314'),
        '--color-background-surface': const AstryxTokenValue('#1e1f20'),
        '--color-background-muted': const AstryxTokenValue('#282a2c'),
        '--color-background-card': const AstryxTokenValue('#282a2c'),
        '--color-background-popover': const AstryxTokenValue('#333537'),
        // Text.
        '--color-text-primary': const AstryxTokenValue('#e3e3e3'),
        '--color-text-secondary': const AstryxTokenValue('#c4c7c5'),
        // Border.
        '--color-border': const AstryxTokenValue('#444746'),
        // Accent text/icon follow the Gemini link blue.
        '--color-text-accent': const AstryxTokenValue('#8ab4f8'),
        '--color-icon-accent': const AstryxTokenValue('#8ab4f8'),
        // Gemini radii: generous rounds.
        '--radius-element': const AstryxTokenValue('12px'),
        '--radius-container': const AstryxTokenValue('24px'),
        '--radius-page': const AstryxTokenValue('28px'),
      },
    ),
  );

  /// The resolved dark theme, ready for [AstryxThemeProvider].
  static final AstryxThemeData dark = AstryxThemeData.resolve(
    theme: theme,
    mode: AstryxThemeMode.dark,
  );

  /// The Material fallback palette, kept in sync so remaining Material
  /// widgets match the Astryx surfaces.
  static ThemeData materialDark() {
    final cardShape = BorderRadius.circular(24);
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: dark.color(AstryxColorToken.backgroundBody),
      cardTheme: CardThemeData(
        color: dark.color(AstryxColorToken.backgroundSurface),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: cardShape),
        margin: EdgeInsets.zero,
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        iconColor: dark.color(AstryxColorToken.textSecondary),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: dark.color(AstryxColorToken.backgroundSurface),
        modalBackgroundColor: dark.color(AstryxColorToken.backgroundSurface),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        showDragHandle: true,
        dragHandleColor: dark.color(AstryxColorToken.textSecondary),
      ),
      colorScheme: ColorScheme.dark(
        primary: dark.color(AstryxColorToken.accent),
        onPrimary: const Color(0xFF062e6f),
        secondary: dark.color(AstryxColorToken.textAccent),
        onSecondary: const Color(0xFF062e6f),
        surface: dark.color(AstryxColorToken.backgroundSurface),
        onSurface: dark.color(AstryxColorToken.textPrimary),
        surfaceContainerHighest: dark.color(AstryxColorToken.backgroundMuted),
        outline: dark.color(AstryxColorToken.border),
        outlineVariant: const Color(0xFF2a2a2a),
      ),
      fontFamily: 'PlusJakartaSans',
    );
  }
}
