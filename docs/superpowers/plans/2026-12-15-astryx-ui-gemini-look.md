# Astryx UI Adoption Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace forui/AppTheme with astryx_ui and restyle all 12 routes to the Gemini-app dark look.

**Architecture:** `AstryxThemeProvider` (astryx neutral theme, dark mode, Gemini token overrides) wraps the existing `MaterialApp` in `lib/app.dart`; screens are restyled in place with astryx_ui components. Data layer untouched.

**Tech Stack:** Flutter 3.44.1, Dart ^3.11, astryx_ui ^0.0.8-dev, flutter_riverpod.

**Spec:** `docs/superpowers/specs/2026-12-15-astryx-ui-design.md`

## Global Constraints

- astryx_ui `^0.0.8-dev`; remove `forui`.
- Gemini palette verbatim from spec (background `#131314`, surface `#1e1f20`, high `#282a2c`, highest `#333537`, text `#e3e3e3`, muted `#c4c7c5`, outline `#444746`, accent `#a8c7fa`, link `#8ab4f8`, gradient `#4285f4→#9b72cb→#d96570`, radii 24–28/12).
- Keep Riverpod, named routes in `lib/app.dart`, Plus Jakarta Sans.
- No data-layer changes. Subagents (if any) run on Deepseek V4 flash.

## Review Focus

- Dark-mode contrast: muted text `#c4c7c5` on `#1e1f20` must stay readable in every restyled widget (pinned by analyze+visual check in each task).
- Theme propagation: screens that push routes via `Navigator` must still see Astryx tokens (smoke test Task 2).
- Gradient text legibility on `#131314` (home greeting, Task 3).
- Composer/dock must not overlap content under keyboard inset (chat, Task 4).
- `flutter analyze` must end with zero issues on every commit.

---

### Task 1: Dependencies

**Files:** Modify `pubspec.yaml`

- [ ] Add `astryx_ui: ^0.0.8-dev`, remove `forui: ^0.10.0+1`
- [ ] `flutter pub get` succeeds; `flutter analyze` unchanged

### Task 2: Theme wiring + smoke test

**Files:**
- Create: `lib/core/theme/astryx_theme.dart`, `test/theme_smoke_test.dart`
- Modify: `lib/app.dart`

**Interfaces:**
- Produces: `AstryxTheme.geminiDark` (static `AstryxThemeData`) consumed by all later tasks; `LemonApp` unchanged public API.

- [ ] Write failing widget test: pumping `LemonApp` builds; home renders; a Astryx token lookup inside the tree resolves to `#131314` background
- [ ] Run: `flutter test test/theme_smoke_test.dart` → FAIL (no provider yet)
- [ ] Implement `astryx_theme.dart`: `AstryxThemeProvider` + neutral dark + token overrides from spec; wrap `MaterialApp`
- [ ] Run test → PASS; commit `feat: adopt astryx_ui theme provider`

### Task 3: Home screen

**Files:** Modify `lib/features/home/presentation/home_screen.dart` + its `widgets/`
- [ ] Gradient greeting (spec gradient), suggestion chips as Astryx selectable cards, prompt dock pill, today events on Astryx cards
- [ ] `flutter analyze` clean; commit

### Task 4: Chat screen

**Files:** Modify `lib/features/chat/presentation/chat_screen.dart`, `widgets/message_bubble.dart`, `widgets/typing_indicator.dart`
- [ ] `ChatMessage`/`ChatComposer`-based layout; input dock = rounded pill w/ send icon; markdown via astryx chat module or existing bubble styling with tokens
- [ ] `flutter analyze` clean; commit

### Task 5: Schedule

**Files:** Modify `lib/features/schedule/presentation/schedule_screen.dart` (+widgets)
- [ ] Cards/surfaces/buttons on spec tokens; analyze; commit

### Task 6: Timeblock

**Files:** Modify `lib/features/timeblock/presentation/time_block_screen.dart` (+widgets)
- [ ] Same treatment; analyze; commit

### Task 7: Kanban

**Files:** Modify `lib/features/kanban/presentation/kanban_board_screen.dart` (+widgets)
- [ ] Column/card surfaces on spec tokens; drag affordances keep Material where needed; analyze; commit

### Task 8: Settings + sub-screens

**Files:** Modify `lib/features/settings/presentation/*.dart` (settings, profile, notifications, appearance, skills, ai_engine, data)
- [ ] Astryx cards, nav rows, inputs, checkboxes on spec tokens; analyze; commit

### Task 9: Final verification

- [ ] `flutter analyze` zero issues; `flutter test` green; every route hot-renders; commit any stragglers
