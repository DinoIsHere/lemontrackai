# Professional Schedule / Timeblock / Kanban Rework — Design

Date: 2026-12-15 · Status: approved by partner ("approve, copy existing apps' UI/UX")

## Intent & why

Upgrade schedule, timeblock, and kanban from flat list screens to
professional-grade views modeled on apps that already solved the UX:
**Google Calendar** (day timeline + now-line), **Sunsama** (focus stats),
**Trello** (drag-and-drop board). Gemini dark look and astryx_ui tokens carry
over unchanged.

## Approaches considered

1. **Custom day-timeline widget shared by schedule & timeblock (chosen)** —
   hour ruler, time-positioned event cards, overlap columns, now-line. One
   well-tested widget, two consumers. Mirrors Google Calendar's day view.
2. Table/adaptive package (`syncfusion_flutter_calendar`) — rejected: heavy
   dependency, off-palette theming, against astryx-native goal.
3. Keep lists, polish only — rejected: partner asked for a rework.

## Goals / non-goals

- Goals: timeline views, now-line, drag-and-drop kanban, focus stats,
  restyled editors, token-consistent empty states.
- Non-goals: no data-layer/schema changes (Isar repos untouched), no week-view
  paging, no recurring events, no reminders scheduling.

## Anti-goals

- Do not invent novel interaction patterns — follow Google Calendar /
  Trello / Sunsama conventions.

## Authoritative UX decisions

- **Timeline**: 24h scrollable, `hourHeight = 64px`, initial scroll to
  `max(now - 1h, 7:00)`. Left gutter = time labels (60px). Events positioned
  `top = minutesSinceMidnight/60*hourHeight`, `height = duration/60*hourHeight`
  (min 24px). Overlaps: greedy column packing. Now-line: red `#f28b82` pill +
  gutter label, updates every 60s. Tap empty slot (hour) → editor prefilled
  with that hour. Tap event → edit.
- **Week strip**: dots under days with events; "Today" chip jumps to today.
- **Timeblock stats**: focus minutes today + progress toward 4h daily goal
  (Sun-samas-style header). Focus blocks accent-tinted with ⚡ prefix.
- **Kanban**: horizontal scroll, fixed 280px columns, column header
  (title, count, add button), `LongPressDraggable` + `DragTarget` between
  columns with drop-target highlight, priority chip (due date ≤3 days =
  "Soon", overdue = red), done = strikethrough, popup menu stays as fallback.
- **Editors**: bottom sheets restyled — 28px top radius, surface `#1e1f20`,
  Astryx-styled labels/buttons, grab handle.
- Haptics: `HapticFeedback` on drag start / drop (medium impact).

## Left to the builder

Exact paddings, animation curves, sheet field ordering; any Material fallback
where astryx lacks a component (keep token-consistent).
