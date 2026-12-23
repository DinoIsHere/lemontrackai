import 'package:astryx_ui/astryx_ui.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// The LemonTrack Google-style theme.
///
/// One light-dark token definition drives both Astryx and the Material
/// fallback: Google surfaces in light, the Gemini dark palette in dark.
/// See docs/superpowers/specs/2026-12-23-google-style-restyle-design.md.
class LemonTheme {
  LemonTheme._();

  /// The Astryx theme definition (unresolved, mode-agnostic).
  static final AstryxDefinedTheme theme = defineTheme(
    AstryxDefineThemeInput(
      name: 'lemontrackai-google',
      extendsTheme: neutralTheme,
      tokens: <String, AstryxTokenValue>{
        '--color-accent':
            const AstryxTokenValue.lightDark('#0B57D0', '#A8C7FA'),
        '--color-on-accent':
            const AstryxTokenValue.lightDark('#FFFFFF', '#062E6F'),
        '--color-background-body':
            const AstryxTokenValue.lightDark('#FFFFFF', '#131314'),
        '--color-background-surface':
            const AstryxTokenValue.lightDark('#F8FAFD', '#1E1F20'),
        '--color-background-muted':
            const AstryxTokenValue.lightDark('#F0F4F9', '#282A2C'),
        '--color-background-card':
            const AstryxTokenValue.lightDark('#F0F4F9', '#282A2C'),
        '--color-background-popover':
            const AstryxTokenValue.lightDark('#FFFFFF', '#333537'),
        '--color-text-primary':
            const AstryxTokenValue.lightDark('#1F1F1F', '#E3E3E3'),
        '--color-text-secondary':
            const AstryxTokenValue.lightDark('#444746', '#C4C7C5'),
        '--color-border':
            const AstryxTokenValue.lightDark('#DADCE0', '#444746'),
        '--color-text-accent':
            const AstryxTokenValue.lightDark('#0B57D0', '#8AB4F8'),
        '--color-icon-accent':
            const AstryxTokenValue.lightDark('#0B57D0', '#8AB4F8'),
        // Google shape scale: 12 element / 16 container / 28 page.
        '--radius-element': const AstryxTokenValue('12px'),
        '--radius-container': const AstryxTokenValue('16px'),
        '--radius-page': const AstryxTokenValue('28px'),
      },
    ),
  );

  /// The resolved light theme.
  static final AstryxThemeData light = AstryxThemeData.resolve(
    theme: theme,
    mode: AstryxThemeMode.light,
  );

  /// The resolved dark theme.
  static final AstryxThemeData dark = AstryxThemeData.resolve(
    theme: theme,
    mode: AstryxThemeMode.dark,
  );

  /// Material fallback for light mode.
  static ThemeData materialLight() => _material(AstryxThemeMode.light);

  /// Material fallback for dark mode.
  static ThemeData materialDark() => _material(AstryxThemeMode.dark);

  static ThemeData _material(AstryxThemeMode mode) {
    final isDark = mode == AstryxThemeMode.dark;
    final t = isDark ? dark : light;
    final brightness = isDark ? Brightness.dark : Brightness.light;
    Color c(AstryxColorToken token) => t.color(token);

    final accent = c(AstryxColorToken.accent);
    final onAccent = c(AstryxColorToken.onAccent);
    final body = c(AstryxColorToken.backgroundBody);
    final surface = c(AstryxColorToken.backgroundSurface);
    final muted = c(AstryxColorToken.backgroundMuted);
    final popover = c(AstryxColorToken.backgroundPopover);
    final textPrimary = c(AstryxColorToken.textPrimary);
    final textSecondary = c(AstryxColorToken.textSecondary);
    final border = c(AstryxColorToken.border);
    final error = isDark ? const Color(0xFFF2B8B5) : const Color(0xFFB3261E);

    final base = ThemeData(brightness: brightness, useMaterial3: true);
    final textTheme = GoogleFonts.robotoTextTheme(base.textTheme)
        .apply(bodyColor: textPrimary, displayColor: textPrimary)
        .copyWith(
          headlineSmall: GoogleFonts.roboto(
            fontSize: 24,
            fontWeight: FontWeight.w400,
            letterSpacing: 0,
            color: textPrimary,
          ),
          titleLarge: GoogleFonts.roboto(
            fontSize: 22,
            fontWeight: FontWeight.w400,
            letterSpacing: 0,
            color: textPrimary,
          ),
          titleMedium: GoogleFonts.roboto(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.15,
            color: textPrimary,
          ),
          titleSmall: GoogleFonts.roboto(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.1,
            color: textPrimary,
          ),
          bodyLarge: GoogleFonts.roboto(
            fontSize: 16,
            height: 1.5,
            color: textPrimary,
          ),
          bodyMedium: GoogleFonts.roboto(
            fontSize: 14,
            height: 1.45,
            color: textPrimary,
          ),
          bodySmall: GoogleFonts.roboto(fontSize: 12, color: textSecondary),
          labelLarge: GoogleFonts.roboto(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.25,
          ),
          labelMedium: GoogleFonts.roboto(fontSize: 12, letterSpacing: 0.5),
        );

    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: border),
    );
    final focusedInputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: accent, width: 2),
    );
    final buttonTextStyle = GoogleFonts.roboto(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      letterSpacing: 0.25,
    );
    ButtonStyle pillButton({Color? background, Color? foreground}) {
      return ButtonStyle(
        shape: const WidgetStatePropertyAll(StadiumBorder()),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        ),
        textStyle: WidgetStatePropertyAll(buttonTextStyle),
        backgroundColor: background == null
            ? null
            : WidgetStatePropertyAll(background),
        foregroundColor: foreground == null
            ? null
            : WidgetStatePropertyAll(foreground),
      );
    }

    return base.copyWith(
      scaffoldBackgroundColor: body,
      canvasColor: body,
      textTheme: textTheme,
      colorScheme: ColorScheme.fromSeed(
        seedColor: accent,
        brightness: brightness,
      ).copyWith(
        primary: accent,
        onPrimary: onAccent,
        secondary: c(AstryxColorToken.textAccent),
        onSecondary: onAccent,
        surface: surface,
        onSurface: textPrimary,
        surfaceContainerHighest: muted,
        outline: border,
        error: error,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: body,
        foregroundColor: textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: GoogleFonts.roboto(
          fontSize: 22,
          fontWeight: FontWeight.w400,
          color: textPrimary,
        ),
        iconTheme: IconThemeData(color: textPrimary),
        actionsIconTheme: IconThemeData(color: textPrimary),
      ),
      cardTheme: CardThemeData(
        color: muted,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        margin: EdgeInsets.zero,
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        iconColor: textSecondary,
        textColor: textPrimary,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: muted,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: focusedInputBorder,
        errorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: error),
        ),
        focusedErrorBorder: focusedInputBorder.copyWith(
          borderSide: BorderSide(color: error, width: 2),
        ),
        hintStyle: GoogleFonts.roboto(color: textSecondary),
        labelStyle: GoogleFonts.roboto(color: textSecondary),
        helperStyle: GoogleFonts.roboto(fontSize: 12, color: textSecondary),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: pillButton(background: accent, foreground: onAccent),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: pillButton(background: accent, foreground: onAccent),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: pillButton(foreground: c(AstryxColorToken.textAccent))
            .copyWith(side: WidgetStatePropertyAll(BorderSide(color: border))),
      ),
      textButtonTheme: TextButtonThemeData(
        style: pillButton(foreground: c(AstryxColorToken.textAccent)).copyWith(
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        titleTextStyle: GoogleFonts.roboto(
          fontSize: 24,
          fontWeight: FontWeight.w400,
          color: textPrimary,
        ),
        contentTextStyle: GoogleFonts.roboto(
          fontSize: 14,
          height: 1.45,
          color: textSecondary,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            isDark ? const Color(0xFFE3E3E3) : const Color(0xFF303030),
        contentTextStyle: GoogleFonts.roboto(
          color: isDark ? const Color(0xFF1F1F1F) : Colors.white,
        ),
        actionTextColor: isDark ? const Color(0xFF0B57D0) : const Color(0xFFA8C7FA),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        backgroundColor: muted,
        side: BorderSide(color: border),
        labelStyle: GoogleFonts.roboto(fontSize: 13, color: textPrimary),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      sliderTheme: SliderThemeData(
        activeTrackColor: accent,
        thumbColor: accent,
        inactiveTrackColor: accent.withValues(alpha: 0.24),
        overlayColor: accent.withValues(alpha: 0.12),
        trackHeight: 4,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? onAccent : null,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? accent : null,
        ),
        trackOutlineColor: WidgetStatePropertyAll(border),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? accent : textSecondary,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? accent : Colors.transparent,
        ),
        side: BorderSide(color: border, width: 1.5),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: muted,
        circularTrackColor: muted,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: popover,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: GoogleFonts.roboto(color: textPrimary),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(popover),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        modalBackgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        showDragHandle: true,
        dragHandleColor: textSecondary,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: onAccent,
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      iconTheme: IconThemeData(color: textSecondary, size: 22),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: accent,
        selectionColor: accent.withValues(alpha: 0.30),
        selectionHandleColor: accent,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: popover,
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: GoogleFonts.roboto(fontSize: 12, color: textPrimary),
      ),
    );
  }
}
