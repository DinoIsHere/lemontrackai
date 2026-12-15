# Astryx UI Adoption — Gemini Look — Design

Date: 2026-12-15 · Status: approved by partner in conversation

## Intent & why

Replace LemonTrack AI's unused `forui` dependency and hand-rolled `AppTheme` with
**astryx_ui** (pub.dev `astryx_ui ^0.0.8-dev` — the Flutter port of Meta's Astryx
design system, token-compatible with Astryx). Restyle every screen to look like
the **Gemini app**: dark, calm, rounded, blue-accented, with a gradient greeting
and a pill-shaped prompt dock. Deadline: today, one session.

## Goals

- astryx_ui is the single UI library; `forui` removed.
- All 12 routes render in the new look; app still compiles, analyzes clean.
- Native implementation: AstryxThemeProvider inside the existing MaterialApp
  (documented adoption path), no WebView, no rewrite of business logic.

## Non-goals / anti-goals

- No rewrite to React/Astryx (web). No WebView hybrid.
- No changes to data layer (Isar repositories), providers, or llama.cpp wiring.
- No new features — restyling + component swap only.

## Constraints

- Flutter 3.44.1, Dart ^3.11 (satisfies astryx_ui's SDK ≥3.9 / Flutter ≥3.35).
- Keep Riverpod + named routes in `lib/app.dart` intact.
- Keep Plus Jakarta Sans as the type family.
- Partner instruction: any subagent dispatched must use Deepseek V4 flash.

## Approaches considered

1. **AstryxThemeProvider inside MaterialApp (chosen)** — documented native
   adoption path; keeps routes, Riverpod, and Material widgets working while
   Astryx supplies tokens/components. Trade-off: some Material widgets remain
   where Astryx has no equivalent.
2. Full rewrite on `AstryxApp` (WidgetsApp-based) — rejected: breaks Material
   widgets used across screens; not a same-day job.
3. React/Astryx rewrite or WebView hybrid — rejected: different platform, throws
   away local-first stack.

## Gemini dark token values (authoritative)

| Token | Value |
|---|---|
| background | `#131314` |
| surface (container low) | `#1e1f20` |
| surface high | `#282a2c` |
| surface highest | `#333537` |
| on-background / primary text | `#e3e3e3` |
| muted text | `#c4c7c5` |
| outline | `#444746` |
| accent (buttons, active nav, highlights) | `#a8c7fa` |
| link / secondary accent | `#8ab4f8` |
| greeting gradient | `#4285f4 → #9b72cb → #d96570` |
| radius | 24–28 px on cards/dock, 12 px on small controls |

Theme: astryx `neutral` preset, dark mode, with the overrides above.

## Screen order & astryx components

1. Theme wiring — `AstryxThemeProvider(neutralTheme, dark)`, token overrides in
   `lib/core/theme/`.
2. Home — gradient greeting, suggestion chips (Astryx buttons/selectable cards),
   prompt dock (`ChatComposer`-style pill), today events list on Astryx cards.
3. Chat — `ChatLayout`/`ChatMessage`/`ChatComposer` + markdown + typing indicator.
4. Schedule, 5. Timeblock, 6. Kanban — Astryx cards/surfaces, buttons, tokens.
7. Settings + 6 sub-screens — Astryx cards, inputs, checkboxes, nav rows.
8. Final: `flutter analyze` clean, every route smoke-tested.

## Left to the builder

Exact widget composition within each screen, spacing rhythm, and any Material
fallback where astryx_ui lacks an equivalent are the implementer's call, within
the token values above.
