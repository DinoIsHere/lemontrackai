# Google-Style Uniform Restyle — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** One Google-style Material 3 + Astryx theme system with working light/dark/system modes and no per-screen style overrides.

**Architecture:** `lib/core/theme/astryx_theme.dart` becomes `LemonTheme` holding a single light-dark Astryx token definition plus `materialLight()`/`materialDark()` component themes in Roboto. `app.dart` maps `themeModeProvider` to both `AstryxColorMode` and `MaterialApp`. Screens lose hand-rolled AppBar/input styling.

**Tech Stack:** Flutter/Riverpod (existing), `google_fonts` (existing), `astryx_ui` (existing).

**Spec:** `docs/superpowers/specs/2026-12-23-google-style-restyle-design.md`

## Global Constraints

- Both modes resolve from one token definition (`AstryxTokenValue.lightDark`).
- Default mode is System; the Appearance screen must actually change the app.
- Keep each screen's character; remove only redundant style overrides.
- Shape scale: inputs 12, cards 16, dialogs/sheets 28, buttons/chips pill.
- APK/Android E2E remains blocked by the pre-existing isar/AGP issue.

## Review Focus

1. **Light mode with no dark overrides left behind** — every screen readable in both modes. Pinned by Task 2 route smoke in both modes.
2. **Appearance toggle persists and applies immediately** — pinned by Task 2 provider-driven test.
3. **Transparent AppBar removal doesn't change layout/titles** — pinned by existing route smoke tests.
4. **Input decorations stripped without losing labels/hints** — pinned by AI engine widget test still finding fields.
5. **Contrast on accent** (on-accent text on buttons) in both modes — pinned by Task 1 token test.

---

### Task 1: Theme foundation (`LemonTheme`)

**Files:**
- Modify: `lib/core/theme/astryx_theme.dart` (full rewrite, rename class)
- Modify: `lib/main.dart` (preload Roboto)
- Modify: `test/theme_smoke_test.dart`
- Modify: `lib/app.dart` (import/rename only in this task)

**Interfaces:**
- Produces: `LemonTheme.theme` (AstryxDefinedTheme, light-dark tokens), `LemonTheme.light`/`LemonTheme.dark` (AstryxThemeData), `LemonTheme.materialLight()`/`LemonTheme.materialDark()` (ThemeData).
- Tokens: body `#FFFFFF`/`#131314`; surface `#F8FAFD`/`#1E1F20`; muted/container `#F0F4F9`/`#282A2C`; card `#F0F4F9`/`#282A2C`; popover `#FFFFFF`/`#333537`; text primary `#1F1F1F`/`#E3E3E3`; secondary `#444746`/`#C4C7C5`; border `#DADCE0`/`#444746`; accent `#0B57D0`/`#A8C7FA`; on-accent `#FFFFFF`/`#062E6F`; text/icon accent `#0B57D0`/`#8AB4F8`; radii element 12, container 16, page 28.

- [ ] **Step 1: Update tests first** — `theme_smoke_test`: light tokens (`backgroundBody` `#FFFFFF`, accent `#0B57D0`, mode light), dark tokens (`#131314`, accent `#A8C7FA`, mode dark), Material assertions (card radius 16, bottom sheet 28, `appBarTheme.backgroundColor == surface`, `inputDecorationTheme.filled == true`, `filledButtonTheme`/`elevatedButtonTheme` shape `StadiumBorder`, `textTheme.bodyMedium` font family Roboto).
- [ ] **Step 2: Run** `flutter test test/theme_smoke_test.dart` → FAIL.
- [ ] **Step 3: Implement** `LemonTheme` (shared `_base(light, dark)` Material builder parameterized by `AstryxThemeMode`), update `main.dart` preload and `app.dart` references.
- [ ] **Step 4: Run** → PASS. Commit: `feat: Google-style LemonTheme (light+dark tokens, Roboto, component themes)`.

---

### Task 2: Wire the Appearance toggle

**Files:**
- Modify: `lib/app.dart` (watch `themeModeProvider`; map to `AstryxColorMode`; `MaterialApp(theme:, darkTheme:, themeMode:)`)
- Test: `test/theme_mode_wiring_test.dart`

**Interfaces:**
- Consumes: `themeModeProvider` (existing), `LemonTheme.materialLight()/materialDark()` (Task 1).

- [ ] **Step 1: Failing test** — pump `LemonApp`; initial `MaterialApp.themeMode == ThemeMode.system`; `container.read(themeModeProvider.notifier).setMode(ThemeMode.light)` then pump → `themeMode == ThemeMode.light` and `AstryxTheme.of(context).mode == AstryxThemeMode.light`.
- [ ] **Step 2: Run → FAIL.**
- [ ] **Step 3: Implement.** Also update `routes_smoke_test` to assert light body by default and add a dark-brightness pass.
- [ ] **Step 4: Run → PASS.** Commit: `feat: wire Appearance theme mode into Astryx + MaterialApp`.

---

### Task 3: Screen cleanup (uniformity)

**Files:**
- Modify: 12 screens/widgets with `AppBar(backgroundColor: Colors.transparent, elevation: 0)` (home, chat, schedule, timeblock, kanban, settings ×7)
- Modify: `lib/features/settings/presentation/ai_engine/connections_section.dart`, `local_model_section.dart` and other files with `border: OutlineInputBorder()` decorations (keep labels/hints)
- Test: existing `routes_smoke_test`, `ai_engine_screen_test`, full suite

**Interfaces:** Consumes Task 1 theme; produces screens that inherit styling.

- [ ] **Step 1: Remove AppBar overrides** (keep titles/actions/leading exactly).
- [ ] **Step 2: Strip redundant input borders** (mechanical: inline `, border: OutlineInputBorder()` and border-only lines inside `InputDecoration`; leave explicit non-default borders if any).
- [ ] **Step 3:** `flutter analyze` clean; `flutter test` full suite PASS (AI engine tests still find fields by controller/label).
- [ ] **Step 4:** Commit: `refactor: screens inherit Google theme (no per-screen AppBar/input overrides)`.

---

### Task 4: Verification

- [ ] `flutter analyze && flutter test` clean.
- [ ] Visual smoke on Windows/Chrome if available (`flutter run -d chrome`) for both modes; record result in the commit message honestly.
- [ ] Confirm Android limitations unchanged (isar APK block, no device) and state them, never claim Android E2E.

## Self-review

- Spec coverage: tokens/type/shape T1, wiring T2, cleanup T3, verification T4. Non-goals respected.
- Type consistency: `LemonTheme` names used identically in T1/T2/T4; `themeModeProvider` unchanged.
- Review Focus: each pinned in T1/T2.
- Proportion: plan ~1.5× spec.
