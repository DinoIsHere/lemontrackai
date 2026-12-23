# Assignment Tracker with Reminders and Cross-Feature Sync — Design

Date: 2026-12-23
Status: Approved by user (chat, 2026-12-23)
Approach chosen: B (first-class Assignment slice with linked projections)

## Intent and why

LemonTrackAI has Kanban cards (tasks with due dates), Schedule events, Time
Blocks, and a Home dashboard, but no way to track school assignments as their
own thing: subject, due date, submission status, and a reminder before the
deadline. The user wants an **assignment tracker** with **reminders** that
**syncs up with every feature** — an assignment should show up on the Kanban
board, on the Schedule, in the Home dashboard, and be plannable as a Time
Block without re-typing it.

The data model already anticipated links (`KanbanCard.linkedEventId` /
`linkedTimeBlockId`, `TimeBlock.linkedTaskId`) but nothing sets them today.
This feature finally uses them.

## Goals

Phase 1 — Assignment slice + in-app reminders + live sync:
- New feature slice `lib/features/assignments/` in the app's existing shape:
  domain, repository interface, local JSON repository, controller, screen,
  editor sheet, provider wiring, drawer entry, named route `/assignments`.
- An assignment carries: title, subject, notes, due date/time, status
  (`pending / inProgress / done`), reminder offset (at due, 1 h, 1 day,
  2 days before).
- Cross-feature sync, both directions where it makes sense:
  - **Schedule:** a linked `ScheduleEvent` (category `school`) is created at
    the due time and kept in step with title/due date.
  - **Kanban:** a linked `KanbanCard` is created and kept in step with
    title/status/due date.
  - **Time Block:** an assignment action opens the existing time-block editor
    prefilled and linked to the assignment's Kanban card.
  - **Home dashboard:** a due-assignments card lists overdue, due today, and
    due-this-week assignments; a reminder banner appears when an assignment is
    inside its reminder window.
  - **Completion:** marking an assignment done (from the assignments screen
    or by moving its Kanban card to Done) moves the Kanban card to Done and
    removes its generated Schedule event so completed work does not linger on
    the calendar; marking it pending again recreates the event.
  - **Deletion:** deleting an assignment removes its generated Schedule event
    and Kanban card and clears (does not delete) any user Time Block linked to
    it.
- In-app reminder surfacing honors the existing `remindersEnabled` toggle in
  `notifications_provider.dart`.

Phase 2 — OS local notifications (cuttable at approval):
- Real device notifications at `dueDate - reminderOffset` via
  `flutter_local_notifications`, rescheduled on edit, cancelled on
  delete/complete, gated by both `pushEnabled` and `remindersEnabled`.

## Non-goals

- Grades, GPA, weighting, rubrics.
- Recurring assignments or multi-part assignments (one card = one due date).
- Extracting assignments from chat / AI tool-calling ("Homework Tracking"
  skill row in Settings stays a static toggle for now).
- Subjects as their own entity (subject is a free-text string with
  suggestions from existing assignments).
- Cloud sync, sharing, multi-user.
- Isar schema for assignments — the Isar repositories exist but nothing wires
  them at runtime; every live feature uses `LocalStore` JSON.

## Constraints (verified 2026-12-23)

- Live repositories (`Local*Repository`) persist via `LocalStore`
  (SharedPreferences JSON). `repository_providers.dart` wires only the Local
  implementations.
- `NotificationsNotifier` has toggles only; it does not schedule anything.
  `flutter_local_notifications` is NOT in `pubspec.yaml` today.
- `AndroidManifest.xml` has only `INTERNET`; Phase 2 needs
  `POST_NOTIFICATIONS` and the plugin's receivers.
- Controllers are `StateNotifier`s with no cross-controller awareness;
  screens watch their own controller.
- `test/routes_smoke_test.dart` iterates every simple route and asserts it
  renders; `/assignments` must be added there.
- Existing editor sheets (`event_editor_sheet.dart`,
  `kanban_card_editor_sheet.dart`, `time_block_editor_sheet.dart`) set the
  pattern for bottom-sheet editing.
- Verification is `flutter analyze` + `flutter test`; APK build stays blocked
  by the pre-existing isar/AGP issue, and device notification delivery can
  only be verified on a real device (state that plainly, never claim it).

## Approaches considered

1. **A — Fold into Kanban:** add `subject` + `reminderOffset` to
   `KanbanCard`, filter board by subject. Cheapest, but Kanban carries fields
   that aren't task-shaped and sync to Schedule/Home stays partial.
2. **B — First-class Assignment slice with linked projections (chosen):**
   own slice, own storage, generates and maintains linked Schedule event +
   Kanban card, Home surface, reminders. Most code, but the only option that
   actually syncs everywhere. Chosen by the user.
3. **C — Generic link table refactor:** rebuild all slices around shared
   links. Cleanest long-term, too large for a quick request.

## Domain

`lib/features/assignments/domain/assignment.dart`

```dart
enum AssignmentStatus { pending, inProgress, done }

class Assignment {
  final String id;              // uuid
  final String title;
  final String subject;
  final String? notes;
  final DateTime dueDate;       // date + time
  final AssignmentStatus status;
  final Duration reminderOffset; // default Duration(days: 1)
  final String? linkedEventId;
  final String? linkedKanbanCardId;
}
```

Status mapping to Kanban: `pending → todo`, `inProgress → inProgress`,
`done → done`.

## Storage

- `LocalStore`: new key `assignments` with
  `getAssignmentsJson()` / `saveAssignmentsJson(list)` following the existing
  methods.
- `AssignmentRepository` abstract: `getAll`, `create`, `update`, `delete`.
- `LocalAssignmentRepository` maps `Assignment` ↔ JSON map, mirrors the
  `LocalKanbanRepository` pattern (uuid when id empty, sort by due date).
- `assignmentRepositoryProvider` added to
  `lib/providers/repository_providers.dart` returning the Local impl.

## Sync design

`lib/features/assignments/data/assignment_link_service.dart` — a plain class
constructed with the four repositories (`AssignmentRepository`,
`ScheduleRepository`, `KanbanRepository`, `TimeBlockRepository`). It is the
single place that knows how projections are created, updated, and removed.

Projections it owns:
- **Schedule event:** `title` = assignment title, `start` = `dueDate`,
  `end` = `dueDate + 1h`, `category` = `school`, `description` = subject +
  notes (if any).
- **Kanban card:** `title` = assignment title, `description` =
  `"[subject] notes"`, `status` = mapped status, `dueDate` = `dueDate`,
  `order` = 0, `linkedEventId` = assignment's `linkedEventId`.

Operations (all write through the repositories, never call controllers):
- `createAssignment(draft)` → saves assignment, creates event + card, saves
  assignment again with both link ids.
- `updateAssignment(updated)` → upserts linked event and card (recreates a
  projection if its link id is missing or the record no longer exists —
  self-healing); saves assignment.
- `deleteAssignment(id)` → deletes linked event and linked Kanban card;
  clears `linkedTaskId` on any time block pointing at the deleted card
  (time blocks themselves are kept — they are the user's focus time); deletes
  the assignment.
- `applyKanbanCardChange(card)` → if a card id matches an assignment's
  `linkedKanbanCardId`, maps card status back onto the assignment status and
  saves. Called by `KanbanController` after `moveCard`/`updateCard`.
- `applyEventChange(event)` / `applyEventDeleted(eventId)` → if an event id
  matches an assignment's `linkedEventId`: edit updates the assignment title
  and due date (last write wins; the event end is not authoritative);
  deletion clears `linkedEventId` so the next assignment edit re-creates the
  event.

Wiring (minimal, no new state-management pattern):
- Controllers gain access to the link service via providers
  (`assignmentLinkServiceProvider`).
- `AssignmentController` (`assignmentControllerProvider`, `AsyncValue<List<Assignment>>`)
  exposes `createAssignment`, `updateAssignment`, `deleteAssignment`,
  `markDone/markPending`, `planStudySession` — each delegates to the link
  service and then refreshes.
- `KanbanController` and `ScheduleController` call the corresponding
  `apply*` hooks after their own writes.
- After any cross-slice write, the writing controller invalidates the sibling
  controllers (`assignmentControllerProvider`, `kanbanControllerProvider`,
  `scheduleControllerProvider`, `timeBlockControllerProvider`) so every
  screen re-reads fresh data. Controllers receive `Ref` for this.

`planStudySession(assignment)` is a UI flow, not a service method: the
assignments screen opens `TimeBlockEditorSheet` prefilled with title
`"Study: <title>"`, a default slot (2 h before due → 30 min before due), and
`linkedTaskId = assignment.linkedKanbanCardId`. Saving goes through the
existing `timeBlockControllerProvider.createBlock`.

## Reminders

Phase 1 (in-app):
- `lib/features/assignments/domain/assignment_reminder.dart` — pure helpers.
  **Done assignments are excluded from every bucket and from the Home due
  card** (settled by builder check): every helper below returns false when
  `status == done`. Buckets are disjoint and evaluated with precedence
  overdue → today → this week → later:
  - `isOverdue(a, now)`: `dueDate < now` (not done)
  - `isDueToday(a, now)`: due on the same calendar day as `now`
  - `isDueThisWeek(a, now)`: due after today and before the end of the
    current calendar week (Monday-based, same `startOfWeek` convention as
    `core/utils/date_utils.dart`, used by Home)
  - `isReminderWindow(a, now)`: not done &&
    `now >= dueDate - reminderOffset` — with no upper bound, so the "At due"
    option (offset zero) lights up at/after the due time together with the
    red overdue styling instead of being a dead option
  - `upcomingReminders(assignments, now)` used by Home.
- Home: new `AssignmentsDueCard` widget; shows overdue (red), today
  (orange), this week (neutral), tapping opens `/assignments`. Done
  assignments never appear here. When `remindersEnabled` and at least one
  assignment is in its reminder window, the card shows a highlighted
  reminder row ("Due in 3 h: Math worksheet"). When the toggle is off, the
  plain due list still shows, only the reminder highlight is suppressed.
- Assignments screen groups by Overdue / Today / This week / Later, with a
  **Done** group at the bottom so completed items remain reachable for
  un-completing; shows a bell icon when inside the reminder window.

Phase 2 (OS notifications, cuttable):
- Add `flutter_local_notifications` (+ timezone for `zonedSchedule`).
- `AssignmentReminderScheduler` abstract: `syncAll(List<Assignment>)`
  schedules one notification per non-done assignment due in the future at
  `dueDate - reminderOffset` and cancels stale ones; `cancelAll()`.
- `LocalNotificationScheduler` implements it; `NoopReminderScheduler` is the
  default in tests and on unsupported platforms.
- Called from `AssignmentController` after mutations and once at app start;
  gated by `notificationsProvider` (`pushEnabled && remindersEnabled`), and
  toggling reminders off in Settings cancels all scheduled assignment
  notifications.
- Platform setup: Android `POST_NOTIFICATIONS` permission + plugin receivers
  in the manifest; iOS permission request via the plugin. Notification
  permission is requested the first time reminders are enabled.

## UI

- `AssignmentsScreen` at route `/assignments`, drawer entry "Assignments"
  (`Icons.assignment_outlined`) between Kanban and the divider.
- FAB opens `AssignmentEditorSheet`: title, subject (text field with
  suggestion chips from existing subjects), notes, due date + time picker,
  reminder offset dropdown (At due / 1 hour / 1 day / 2 days), status
  dropdown.
- Assignment tile: subject chip, title, due label, status; actions: edit,
  mark done/pending, plan study session, delete (confirmation dialog).
- Home: `AssignmentsDueCard` placed with the schedule widget.
- Styling follows the existing Astryx theme tokens like neighbouring screens.

## Testing

All tests use `SharedPreferences.setMockInitialValues({})` with real Local
repositories.
- `assignment_repository_test.dart`: round-trip create/update/delete/sort.
- `assignment_link_service_test.dart`: create makes event + card with links;
  update propagates title/date/status; delete removes projections and clears
  time-block link; kanban status change updates assignment status; schedule
  edit updates assignment; deleted projection is recreated on next save.
- `assignment_reminder_test.dart`: grouping + reminder-window rules across
  offsets, statuses, and toggle states.
- `assignments_screen_test.dart`: screen renders from empty state; creating
  an assignment via the editor writes an assignment plus the two projections.
- `routes_smoke_test.dart`: add `/assignments`; timer-based tests must not
  leave pending timers.
- Phase 2: fake scheduler verifies scheduling/rescheduling/cancelling and
  gating by notification settings.
- Verification: `flutter analyze` and `flutter test` clean.

## Calls made by the assistant

- Approach B chosen by the user; details below are assistant calls the user
  can override at approval:
  - In-app reminders in Phase 1, OS notifications as a separate cuttable
    Phase 2 (the notification-delivery question was left open).
  - Assignment storage as local JSON, no Isar schema (Isar repos are unwired
    in this codebase).
  - Assignment is source of truth for title/due date; Schedule event and
    Kanban card are projections, recreated if deleted (self-healing).
  - Deleting an assignment keeps user Time Blocks and only clears their link.
  - Study sessions are user-created via the existing time-block editor, not
    auto-generated.
  - Status model is `pending / inProgress / done` mapped onto the existing
    Kanban columns.
  - Default reminder offset is 1 day before.
  - (From builder check) Done assignments are excluded from Overdue/Today/
    This week on both Home and the assignments screen, and live in a Done
    group at the bottom of the assignments screen; marking done deletes the
    generated Schedule event while the Kanban card stays in Done, and
    un-completing recreates it.
  - (From builder check) Due buckets are disjoint with precedence overdue →
    today → this week → later; "this week" is the current Monday-based
    calendar week (`startOfWeek`), counting only days after today.
  - (From builder check) `isReminderWindow` has no upper bound, so "At due"
    (offset zero) and overdue items both light up the reminder highlight
    while pending.

## Resolved question

- Phase 2 (OS local notifications) is in scope: the user approved the whole
  design with "just go for it ... until it is done and robust", so both
  phases are implemented in one plan.

## What's left to the builder

- Exact visual layout/field order of the editor sheet and Home card within
  existing Astryx patterns.
- Where to place `/assignments` in `LemonDrawer` ordering details.
- Phase 2 platform-file specifics and timezone initialization.
- Whether to surface a quick "Add assignment" action from Home (optional, not
  required by this design).
