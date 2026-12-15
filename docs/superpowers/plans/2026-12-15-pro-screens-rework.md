# Professional Schedule/Timeblock/Kanban Rework Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rework schedule, timeblock, and kanban into Google-Calendar/Sunsama/Trello-grade views using astryx_ui tokens.

**Architecture:** New shared `DayTimeline` widget (hour ruler, time-positioned cards, overlap columns, now-line) consumed by schedule & timeblock; kanban rebuilt as a horizontal drag-and-drop board; editor sheets restyled. Data layer untouched.

**Tech Stack:** Flutter 3.44.1, astryx_ui ^0.0.8-dev, flutter_riverpod.

**Spec:** `docs/superpowers/specs/2026-12-15-pro-screens-rework-design.md`

## Global Constraints

- All spec "Authoritative UX decisions" values verbatim (hourHeight 64, gutter 60, min card height 24, now-line `#f28b82`, columns 280px, focus goal 4h).
- No changes to `lib/features/*/data/`, domain models, or providers.
- `flutter analyze` zero issues and full test suite green at every commit.
- Subagents (if any) on Deepseek V4 flash.

## Review Focus

- Timeline position math with events starting before 7:00 / after 23:00 and midnight-crossing events (clamped, never negative offsets).
- Overlap packing must not produce overlapping cards for >2 simultaneous events.
- Kanban drop into same column must not reorder/duplicate.
- Now-line timer must be cancelled on dispose (no setState-after-dispose).
- Analyze + tests green each commit.

---

### Task 1: DayTimeline widget + overlap math (TDD)

**Files:**
- Create: `lib/shared/widgets/day_timeline.dart`, `lib/shared/widgets/timeline_layout.dart`, `test/timeline_layout_test.dart`

**Interfaces:**
- Produces (later tasks consume):
  - `TimelineSlot { double top; double height; int column; int columns; }`
  - `List<TimelineSlot> layoutDayEvents(List<({DateTime start, DateTime end})> events, {double hourHeight})`
  - `DayTimeline({required List<DayTimelineItem> items, required DateTime day, DayTimelineTapCallbacks callbacks})` where `DayTimelineItem {String id; String title; DateTime start; DateTime end; Color color; bool accent; String? subtitle;}`
  - Tap callbacks: `onItemTap(id)`, `onSlotTap(hour)`.

- [ ] Write failing tests for `layoutDayEvents`: single event 9:00–10:00 at hourHeight 64 → top 576.0±0.1, height 64.0±0.1, 1 column; two overlapping events 9:00–11:00 & 9:30–10:30 → same column count 2, distinct columns; three events 9:00–12:00, 9:30–10:30, 10:00–11:00 → 2 columns, third event reuses column 0; event 23:30–00:30 (crosses midnight) → height clamped to end-of-day, no negative top; before-7:00 event gets correct top (no clamping of top).
- [ ] Run `flutter test test/timeline_layout_test.dart` → FAIL (undefined)
- [ ] Implement `timeline_layout.dart` (pure math, greedy column packing) and `day_timeline.dart` (gutter, scroll from `max(now-1h, 7:00)`, now-line via 60s Timer — cancel in dispose, tap detection)
- [ ] Run tests → PASS; `flutter analyze` clean; commit

### Task 2: Schedule screen on the timeline

**Files:** Modify `lib/features/schedule/presentation/schedule_screen.dart` + `widgets/mini_week_calendar.dart`

**Interfaces:** Consumes `DayTimeline`/`layoutDayEvents`; Produces: none (leaf screen).

- [ ] Replace event list with `DayTimeline`; week strip gets event dots + "Today" chip; slot tap opens `EventEditorSheet` prefilled; item tap opens editor
- [ ] `flutter analyze` clean; `flutter test` green; commit

### Task 3: Timeblock screen (timeline + focus stats)

**Files:** Modify `lib/features/timeblock/presentation/time_block_screen.dart`
- [ ] Stats header (focus minutes today, progress bar vs 4h goal) + `DayTimeline` with accent focus blocks (⚡)
- [ ] `flutter analyze` clean; `flutter test` green; commit

### Task 4: Kanban drag-and-drop board

**Files:** Modify `lib/features/kanban/presentation/kanban_board_screen.dart`, `widgets/kanban_card_editor_sheet.dart`

**Interfaces:** Consumes existing `kanbanControllerProvider.notifier.moveCard(id, status, order)`; Produces: none.

- [ ] Horizontal board: fixed 280px columns, header w/ count + add, `LongPressDraggable` cards, `DragTarget` per column with highlight, priority chip (due ≤3d "Soon", overdue red), done strikethrough, `HapticFeedback.mediumImpact` on start/drop; drop into same column = no-op
- [ ] `flutter analyze` clean; `flutter test` green; commit

### Task 5: Editor sheets restyle (shared Gemini chrome)

**Files:** Modify `lib/features/schedule/presentation/widgets/event_editor_sheet.dart`, `lib/features/timeblock/presentation/widgets/time_block_editor_sheet.dart`, `lib/features/kanban/presentation/widgets/kanban_card_editor_sheet.dart`
- [ ] 28px top radius, `#1e1f20` surface, grab handle, styled save button; behavior unchanged
- [ ] `flutter analyze` clean; `flutter test` green; commit

### Task 6: Final verification + review

- [ ] `flutter analyze` zero; `flutter test` green; routes smoke test still passes
- [ ] Whole-branch review subagent (Deepseek V4 flash), fix Critical/Important in one pass
