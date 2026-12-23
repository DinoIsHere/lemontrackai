# Assignment Tracker Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a first-class Assignment tracker slice with in-app reminders, two-way Schedule/Kanban/Home sync, and OS local notifications.

**Architecture:** New `lib/features/assignments/` slice following the app's vertical-slice shape. Assignments are stored as local JSON (`LocalStore`). A pure `AssignmentLinkService` owns the linked Schedule event and Kanban card projections and propagates edits both ways. Controllers are Riverpod `StateNotifier`s that invalidate sibling controllers after cross-slice writes. Reminders are surfaced in-app (Home card + assignment list) and, in Phase 2, scheduled through `flutter_local_notifications` behind an injectable scheduler interface.

**Tech Stack:** Flutter, flutter_riverpod 2.5, shared_preferences (LocalStore), uuid, intl, flutter_local_notifications + timezone (Phase 2).

**Spec:** `docs/superpowers/specs/2026-12-23-assignment-tracker-design.md`

## Global Constraints

- Live repositories persist via `LocalStore` (SharedPreferences JSON). Do not add an Isar schema for assignments.
- Every test that touches `LocalStore` calls `SharedPreferences.setMockInitialValues({})`.
- UI styling follows the existing Astryx / Material patterns used by `kanban_board_screen.dart` and `event_editor_sheet.dart`; do not invent new theme tokens.
- Done assignments are excluded from Overdue/Today/This week and the Home due card; they live in a Done group on the assignments screen.
- Bucket precedence: overdue → today → this week → later. "This week" is the current Monday-based calendar week (`startOfWeek` in `core/utils/date_utils.dart`), days after today only.
- `isReminderWindow(a, now)` = `a.status != done && !now.isBefore(a.dueDate.subtract(a.reminderOffset))` (no upper bound).
- Default reminder offset: `Duration(days: 1)`.
- Verification commands: `flutter analyze` and `flutter test`. No device verification is claimed.
- Do not break existing tests; run `flutter test` before every task commit.

## Review Focus

1. Past-due assignments created after their due time: must bucket as overdue, appear in the reminder window, create the projections, and never schedule a notification in the past.
2. Deleting the linked Kanban card or Schedule event directly from those screens: the assignment must not point at a dead record; next save self-heals (event/card recreated).
3. Un-completing a done assignment (from the assignments screen or by moving its Kanban card back to To Do): its Schedule event must reappear.
4. Multiple assignments with the same due date/time: each gets its own stable notification id; no collisions that cancel one another.
5. Long titles/subjects/notes: tiles and the Home card truncate with ellipsis and never overflow.

## File Structure

Create:
- `lib/features/assignments/domain/assignment.dart` — `AssignmentStatus`, `Assignment` with sentinel `copyWith`.
- `lib/features/assignments/domain/assignment_reminder.dart` — pure bucket/reminder helpers, offset labels, `formatDueLabel`.
- `lib/features/assignments/data/assignment_repository.dart` — abstract repository.
- `lib/features/assignments/data/local/assignment_repository_local.dart` — `LocalStore` implementation.
- `lib/features/assignments/data/assignment_link_service.dart` — projections + reverse sync + status mapping functions.
- `lib/features/assignments/data/assignment_reminder_scheduler.dart` — scheduler interface, `NoopReminderScheduler`, `ScheduledReminder`, `buildScheduledReminders`, `notificationIdFor`.
- `lib/features/assignments/data/local_notification_scheduler.dart` — `LocalNotificationScheduler` plugin adapter.
- `lib/features/assignments/presentation/assignment_controller.dart` — `assignmentControllerProvider`, `AssignmentController`.
- `lib/features/assignments/presentation/assignments_screen.dart` — list screen.
- `lib/features/assignments/presentation/widgets/assignment_editor_sheet.dart` — editor sheet.
- `lib/features/home/presentation/widgets/assignments_due_card.dart` — Home card.
- Tests: `test/assignment_reminder_test.dart`, `test/assignment_repository_test.dart`, `test/assignment_link_service_test.dart`, `test/assignment_controller_test.dart`, `test/assignments_screen_test.dart`, `test/assignment_reminder_scheduler_test.dart`.

Modify:
- `lib/core/storage/local_store.dart` — assignments JSON accessors.
- `lib/providers/repository_providers.dart` — assignment repository + link service + scheduler providers.
- `lib/features/kanban/presentation/kanban_controller.dart` — Ref + link hooks + invalidate assignments.
- `lib/features/schedule/presentation/schedule_controller.dart` — Ref + link hooks + invalidate assignments/kanban.
- `lib/features/timeblock/presentation/widgets/time_block_editor_sheet.dart` — `initialTitle` + `linkedTaskId` params.
- `lib/features/home/presentation/home_screen.dart` — due card + reload on schedule controller data.
- `lib/features/settings/presentation/notifications_screen.dart` — resync/permission on Reminders toggle.
- `lib/app.dart`, `lib/shared/widgets/lemon_drawer.dart`, `test/routes_smoke_test.dart` — route `/assignments`.
- `lib/main.dart`, `pubspec.yaml`, `android/app/src/main/AndroidManifest.xml` — Phase 2 plugin wiring.

---

### Task 1: Assignment domain and reminder helpers

**Files:**
- Create: `lib/features/assignments/domain/assignment.dart`
- Create: `lib/features/assignments/domain/assignment_reminder.dart`
- Test: `test/assignment_reminder_test.dart`

**Interfaces:**
- Produces: `enum AssignmentStatus { pending, inProgress, done }`; `class Assignment` with fields `id, title, subject, notes, dueDate, status, reminderOffset, linkedEventId, linkedKanbanCardId` and `copyWith` where `notes`, `linkedEventId`, `linkedKanbanCardId` accept explicit `null` (sentinel).
- Produces in `assignment_reminder.dart`: `isOverdue`, `isDueToday`, `isDueThisWeek`, `isReminderWindow`, `upcomingReminders`, `class AssignmentBuckets { overdue, today, thisWeek, later, done }` + `AssignmentBuckets.from(list, now)`, `reminderOffsetLabel(Duration)`, `formatDueLabel(Assignment, DateTime)`.

- [ ] **Step 1: Write failing tests** covering: overdue/today/thisWeek/later/done bucketing with precedence, Monday-week boundary, reminder window with `Duration.zero` and overdue, `upcomingReminders` ordering, `copyWith` clearing nullable links, `formatDueLabel` for overdue/tomorrow/normal date.
- [ ] **Step 2: Run** `flutter test test/assignment_reminder_test.dart` → FAIL (files missing).
- [ ] **Step 3: Implement** both domain files.
- [ ] **Step 4: Run** `flutter test test/assignment_reminder_test.dart` → PASS.
- [ ] **Step 5: Commit** `feat: assignment domain and reminder helpers`.

---

### Task 2: Assignment storage and local repository

**Files:**
- Modify: `lib/core/storage/local_store.dart` (add `_assignmentsKey = 'assignments'`, `getAssignmentsJson`, `saveAssignmentsJson`)
- Create: `lib/features/assignments/data/assignment_repository.dart`
- Create: `lib/features/assignments/data/local/assignment_repository_local.dart`
- Modify: `lib/providers/repository_providers.dart` (add `assignmentRepositoryProvider`)
- Test: `test/assignment_repository_test.dart`

**Interfaces:**
- Produces: `abstract class AssignmentRepository { Future<List<Assignment>> getAllAssignments(); Future<Assignment> createAssignment(Assignment a); Future<Assignment> updateAssignment(Assignment a); Future<void> deleteAssignment(String id); }`
- JSON fields: `id, title, subject, notes, dueDate (ISO), status (name), reminderOffsetMinutes (int), linkedEventId, linkedKanbanCardId`.

- [ ] **Step 1: Write failing tests**: create with empty id assigns uuid; round-trip all fields including `reminderOffset` and links; `getAllAssignments` sorted by dueDate; update upserts; delete removes.
- [ ] **Step 2: Run** `flutter test test/assignment_repository_test.dart` → FAIL.
- [ ] **Step 3: Implement** LocalStore accessors, repository interface, local implementation, provider entry.
- [ ] **Step 4: Run** test → PASS.
- [ ] **Step 5: Commit** `feat: assignment local repository and storage`.

---

### Task 3: Link service projections (create/update/delete + self-heal)

**Files:**
- Create: `lib/features/assignments/data/assignment_link_service.dart`
- Modify: `lib/providers/repository_providers.dart` (`assignmentLinkServiceProvider`)
- Test: `test/assignment_link_service_test.dart`

**Interfaces:**
- Produces: `class AssignmentLinkService` constructed with `assignments, schedule, kanban, timeBlocks` repositories.
- Produces: `KanbanStatus kanbanStatusFor(AssignmentStatus)`, `AssignmentStatus assignmentStatusFor(KanbanStatus)`.
- Produces: `createAssignment(Assignment draft)`, `updateAssignment(Assignment updated)`, `deleteAssignment(String id)`.
- Projection rules: Schedule event title = assignment title, start = dueDate, end = dueDate + 1h, category school, description = `subject` or `subject — notes`; deleted when assignment is done, recreated when un-done. Kanban card title = assignment title, description = `[subject]` + notes, mapped status, dueDate = dueDate, `linkedEventId` kept in sync. Delete removes projections and clears `TimeBlock.linkedTaskId` matching the card id (time blocks kept).

- [ ] **Step 1: Write failing tests**: create → event + card exist and assignment has both link ids; update propagates title/due/status; done removes event, un-done recreates it; self-heal recreates deleted event/card; delete removes event + card and clears time-block link but keeps the block.
- [ ] **Step 2: Run** `flutter test test/assignment_link_service_test.dart` → FAIL.
- [ ] **Step 3: Implement** the service and provider.
- [ ] **Step 4: Run** test → PASS.
- [ ] **Step 5: Commit** `feat: assignment link service projections`.

---

### Task 4: Reverse sync from Kanban and Schedule

**Files:**
- Modify: `lib/features/assignments/data/assignment_link_service.dart`
- Test: `test/assignment_link_service_test.dart` (extend)

**Interfaces:**
- Produces: `Future<Assignment?> applyKanbanCardChange(KanbanCard card)`, `Future<Assignment?> applyKanbanCardDeleted(String cardId)`, `Future<Assignment?> applyEventChange(ScheduleEvent event)`, `Future<Assignment?> applyEventDeleted(String eventId)` — each returns the changed assignment or null when no assignment is linked.

- [ ] **Step 1: Write failing tests**: moving linked card to done marks assignment done and deletes its event; moving back to todo un-completes and recreates the event; card title edit updates assignment title + event title; deleting linked card clears `linkedKanbanCardId`; schedule event edit updates assignment title + due date + card; deleting linked event clears `linkedEventId`; unlinked records return null and change nothing.
- [ ] **Step 2: Run** test → FAIL.
- [ ] **Step 3: Implement** the four apply methods.
- [ ] **Step 4: Run** test → PASS.
- [ ] **Step 5: Commit** `feat: reverse sync from kanban and schedule`.

---

### Task 5: Assignment controller, providers, and controller wiring

**Files:**
- Create: `lib/features/assignments/presentation/assignment_controller.dart`
- Modify: `lib/features/kanban/presentation/kanban_controller.dart`
- Modify: `lib/features/schedule/presentation/schedule_controller.dart`
- Modify: `lib/providers/repository_providers.dart` if needed (`assignmentReminderSchedulerProvider` default `NoopReminderScheduler`)
- Test: `test/assignment_controller_test.dart`

**Interfaces:**
- Produces: `assignmentControllerProvider` (`StateNotifierProvider<AssignmentController, AsyncValue<List<Assignment>>>`) with `createAssignment({required title, required subject, String? notes, required dueDate, status = pending, reminderOffset = 1 day})`, `updateAssignment(Assignment)`, `deleteAssignment(String id)`, `syncReminders()`, `loadAll()`.
- `AssignmentController(Ref ref)` reads repos/services/scheduler from `ref` at call time and invalidates kanban/schedule/timeblock controllers after mutations.
- `KanbanController(Ref, KanbanRepository, AssignmentLinkService)`; `ScheduleController(Ref, ScheduleRepository, AssignmentLinkService)` — call link-service hooks after update/delete/move and invalidate sibling controllers.
- Scheduler gating: `syncReminders()` calls `scheduler.syncAll(assignments)` only when `pushEnabled && remindersEnabled`, else `scheduler.cancelAll()`.

- [ ] **Step 1: Write failing tests** using `ProviderContainer` + `SharedPreferences.setMockInitialValues({})`: controller create writes assignment + projections and refreshes sibling controllers; kanban `moveCard` to done updates assignment + removes event; schedule `updateEvent` updates assignment; scheduler gating with a recording fake scheduler (enabled → syncAll, reminders off → cancelAll).
- [ ] **Step 2: Run** `flutter test test/assignment_controller_test.dart` → FAIL.
- [ ] **Step 3: Implement** controller + provider wiring changes.
- [ ] **Step 4: Run** test → PASS; run full `flutter test` → PASS.
- [ ] **Step 5: Commit** `feat: assignment controller and cross-slice wiring`.

---

### Task 6: Assignments UI, route, drawer, time-block prefill

**Files:**
- Create: `lib/features/assignments/presentation/assignments_screen.dart`
- Create: `lib/features/assignments/presentation/widgets/assignment_editor_sheet.dart`
- Modify: `lib/features/timeblock/presentation/widgets/time_block_editor_sheet.dart` (`initialTitle`, `linkedTaskId`)
- Modify: `lib/app.dart` (`/assignments` route), `lib/shared/widgets/lemon_drawer.dart` (Assignments tile)
- Test: `test/assignments_screen_test.dart`, `test/routes_smoke_test.dart`

**Interfaces:**
- Consumes Task 1–5 interfaces.
- `AssignmentEditorSheet({super.key, this.assignment, this.initialDueDate})`: title, subject (with suggestion chips from existing subjects), notes, due date + time pickers, reminder offset dropdown (At due / 1 hour / 1 day / 2 days), status dropdown; save via `assignmentControllerProvider`.
- `AssignmentsScreen`: groups Overdue / Today / This week / Later / Done (empty groups skipped), tile with subject chip, title (ellipsis), due label, check toggle button (tooltip `Mark done`/`Mark pending`), popup menu (Edit, Plan session, Delete with confirm dialog); FAB opens editor.
- `TimeBlockEditorSheet.linkedTaskId` is passed through to `createBlock`.

- [ ] **Step 1: Write failing tests**: empty state renders; FAB → editor → save creates assignment (and projections in repos); grouped sections render; marking done moves item to Done; long title truncates; drawer/route smoke test includes `/assignments`.
- [ ] **Step 2: Run** tests → FAIL.
- [ ] **Step 3: Implement** screen, editor, route, drawer, time-block params; update `routes_smoke_test.dart`.
- [ ] **Step 4: Run** tests → PASS; full `flutter test`.
- [ ] **Step 5: Commit** `feat: assignments screen, editor, route and drawer entry`.

---

### Task 7: Home dashboard integration

**Files:**
- Create: `lib/features/home/presentation/widgets/assignments_due_card.dart`
- Modify: `lib/features/home/presentation/home_screen.dart`
- Test: `test/assignments_screen_test.dart` or new `test/assignments_home_card_test.dart`

**Interfaces:**
- `AssignmentsDueCard` (ConsumerWidget): hides itself when no pending assignments; shows up to 3 pending items (overdue/today/this week) with ellipsis; when `remindersEnabled` and reminder window non-empty shows highlighted reminder row; "View all" pushes `/assignments`.
- `HomeScreen` adds `const AssignmentsDueCard()` after the Add event row and `ref.listen(scheduleControllerProvider, (_, next) { if (next.hasValue) _load(); })`.

- [ ] **Step 1: Write failing tests**: card hidden when empty; shows overdue/today items; shows reminder row only when reminders enabled; long title no overflow.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement** card + Home wiring.
- [ ] **Step 4: Run** tests → PASS; full `flutter test`.
- [ ] **Step 5: Commit** `feat: home dashboard assignments due card`.

---

### Task 8: OS local notifications (Phase 2)

**Files:**
- Create: `lib/features/assignments/data/assignment_reminder_scheduler.dart`
- Create: `lib/features/assignments/data/local_notification_scheduler.dart`
- Modify: `pubspec.yaml` (`flutter_local_notifications`, `timezone`)
- Modify: `android/app/src/main/AndroidManifest.xml` (`POST_NOTIFICATIONS` + plugin receivers)
- Modify: `lib/main.dart` (plugin init + ProviderScope override)
- Modify: `lib/providers/repository_providers.dart` (default `NoopReminderScheduler`)
- Modify: `lib/features/settings/presentation/notifications_screen.dart` (resync + permission on toggle)
- Modify: `lib/app.dart` (watch assignment controller for startup sync)
- Test: `test/assignment_reminder_scheduler_test.dart`

**Interfaces:**
- `abstract class AssignmentReminderScheduler { Future<void> syncAll(List<Assignment>); Future<void> cancelAll(); Future<void> requestPermission(); }`
- `class ScheduledReminder { final int id; final String title; final String body; final DateTime when; final String payload; }`
- `int notificationIdFor(String id)` stable 31-bit hash.
- `List<ScheduledReminder> buildScheduledReminders(List<Assignment>, DateTime now)` — skips done and past-due (`when` not after `now`).
- `LocalNotificationScheduler(FlutterLocalNotificationsPlugin plugin)` implements the interface using `zonedSchedule` with `tz.TZDateTime.from(when, tz.UTC)` and `AndroidScheduleMode.inexactAllowWhileIdle`.

- [ ] **Step 1: Write failing tests**: pure builder (skips done/past, distinct stable ids for identical due times, body includes title + subject); `LocalNotificationScheduler` with a fake plugin subclass records zonedSchedule/cancelAll calls; `syncAll` cancels before scheduling.
- [ ] **Step 2: Run** `flutter test test/assignment_reminder_scheduler_test.dart` → FAIL.
- [ ] **Step 3: Implement** scheduler files, pubspec/plugin wiring, manifest, main.dart, notifications toggle hook, app startup watch.
- [ ] **Step 4: Run** scheduler test → PASS; full `flutter test` and `flutter analyze` → clean.
- [ ] **Step 5: Commit** `feat: OS local notification reminders for assignments`.
