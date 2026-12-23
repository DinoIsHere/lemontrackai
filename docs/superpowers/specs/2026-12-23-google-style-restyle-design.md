# Google-Style Uniform Restyle — Design

Date: 2026-12-23
Status: Approved by user (chat, 2026-12-23)

## Intent and why

The app currently forces dark mode (`app.dart` hardcodes `AstryxColorMode.dark`
and `ThemeMode.dark`, so the Appearance screen's System/Light/Dark toggle does
nothing), every screen hand-rolls a transparent `AppBar`, ~56 input/button sites
set their own borders, there are no component themes, and the font is Plus
Jakarta Sans. The goal: one uniform, professional, Google-style look.

## Goals

- One token palette, two modes, Google-style: light = `#FFFFFF` body,
  `#F0F4F9` containers, `#1F1F1F` text, `#444746` secondary, `#DADCE0` border,
  `#0B57D0` accent, `#FFFFFF` on-accent. Dark = existing Gemini palette
  (`#131314` body, `#1E1F20` surface, `#282A2C` muted, `#E3E3E3` text,
  `#C4C7C5` secondary, `#444746` border, `#A8C7FA` accent, `#062E6F` on-accent).
  Tokens use `AstryxTokenValue.lightDark`.
- Roboto via `google_fonts` (Material 3 type scale; 22sp app-bar titles).
- Shape scale: inputs 12, cards 16, dialogs/sheets 28, buttons/chips pill.
- Full Material component themes: AppBar (surface, flat), InputDecoration
  (filled, 12 radius, accent focus), Filled/Elevated/Outlined/Text buttons,
  Dialog, SnackBar (floating), Chip, Slider/Switch/Radio/Checkbox, Divider,
  Dropdown, Progress, PopupMenu, ListTile, FAB, Tooltip, TextSelection,
  BottomSheet, plus a full `TextTheme`.
- `themeModeProvider` wired into both `AstryxThemeProvider` and `MaterialApp`
  (`theme`/`darkTheme`/`themeMode`), default System.
- Screens stop overriding: remove the 12 transparent AppBars and redundant
  per-field `OutlineInputBorder()` decorations; keep each screen's character
  (aurora home, chat bubbles, kanban lanes, timeline).

## Non-Goals

- No layout redesign, no new screens or features, no widget-level rewrites.
- No dropping Astryx (it stays the design system for its components).
- No custom font bundling (google_fonts stays dynamic).

## Constraints

- Existing tests keep passing (updated only where the design intentionally
  changes values: card radius 24 → 16, background assertions per mode).
- APK/Android E2E remains blocked by the pre-existing isar/AGP issue.

## Approaches considered

1. **Theme-first uniformity pass (chosen)** — rebuild the theme with component
   themes, wire the mode toggle, strip per-screen overrides.
2. Screen-by-screen restyle — more churn, drift returns.
3. Pure Material 3 replacing Astryx — largest change, discards the design system.

## Design decisions

- Rename `GeminiTheme` → `LemonTheme` (it is no longer Gemini-specific), keep
  `theme` (defined, mode-agnostic), `light`/`dark` resolved data, and
  `materialLight()`/`materialDark()`.
- `main.dart` preloads `GoogleFonts.roboto()`.
- Appearance toggle drives `AstryxColorMode` (system/light/dark) and
  `MaterialApp.themeMode`; `system` follows platform brightness.

## Left to the builder

- Exact token values for derived Material colors (inverse surface, error).
- Which per-field decorations to strip vs. keep (labeled fields keep their
  label text, only the border argument goes).
