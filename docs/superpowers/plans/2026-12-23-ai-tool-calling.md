# AI Tool Calling Layer Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let the AI act in the app (CRUD + queries on assignments, events, kanban cards, time blocks) via a single `apply_action` tool, with user confirmation on destructive actions.

**Architecture:** One tool, one action router. `AIChatService` gains a raw-completion path (native `tools` for OpenAI-compatible providers; prompt-based fenced-JSON fallback for Claude/local). A tool loop parses actions, asks a confirmation gate for `delete_*`, executes via repositories, and feeds results back (max 5 iterations). Wired into `LocalChatRepository.sendMessage`; the confirmation gate surfaces in the chat screen as a Confirm/Cancel bar driven by a Riverpod state provider.

**Tech Stack:** Flutter, Riverpod (StateNotifier/Provider + FutureProvider invalidation), Dio, `flutter_test` (SharedPreferences.setMockInitialValues, mocked Dio per existing `test/ai_chat_service_preset_test.dart`).

**Spec:** `docs/superpowers/specs/2026-12-23-ai-tool-calling-design.md`

## Global Constraints

- Action names and args are exactly the 17 in Task 1's catalog; dates are ISO 8601 strings.
- Persisted chat history stays `List<Map<String, String>>` of user/assistant only — tool/system exchanges are per-turn, never saved.
- Settings, theme, API keys, and UI navigation are NOT actionable in v1.
- Max 5 loop iterations per turn; after that, return a sane reply without error-crashing.
- Only `delete_assignment`, `delete_event`, `delete_card`, `delete_block` are destructive; everything else runs without confirmation.
- Follow existing project patterns: repositories via `providers/repository_providers.dart`, UI invalidation via `ref.invalidate(...)`.

## Review Focus

- Malformed action (unknown name, missing args, non-ISO date like "next Tuesday") must feed an error back to the model for repair, never crash the send. → Pinned in Task 1/4 tests.
- Deleting a nonexistent id must return ok:false with a message, not throw. → Task 2 test.
- A model stuck issuing actions must stop at 5 iterations and reply. → Task 4 test.
- Canceling a confirmation must leave data untouched. → Task 4 test.
- Persisted history must never contain tool/system roles (would break every provider request). → Task 6 test.

---

### Task 1: Action model, catalog, and parser

**Files:**
- Create: `lib/features/chat/data/ai_actions/ai_action.dart`
- Test: `test/ai_action_test.dart`

**Interfaces:**
- Produces (used by Tasks 2, 4, 5, 6):
  - `class AiAction { final String action; final Map<String, dynamic> args; const AiAction(this.action, this.args); }`
  - `class ParsedAction { final AiAction? action; final String? error; bool get ok => action != null; const ParsedAction.action(this.action) : error = null; const ParsedAction.error(this.error) : action = null; }`
  - `ParsedAction parseActionFromToolCall(Map<String, dynamic> assistantMessage)` — reads `choices`-less assistant message map: `message.tool_calls[].function.{name:'apply_action', arguments:<json string>}`; returns first apply_action action, or error if name != 'apply_action' or arguments is not valid JSON of an object with string `action`.
  - `ParsedAction parseActionFromText(String text)` — finds a fenced ```json block containing an object with string `action`, else tries whole-text `jsonDecode`; null/error otherwise.
  - `bool isDestructive(String actionName)`
  - `const Map<String, AiActionSpec> aiActionCatalog` with `class AiActionSpec { final List<String> requiredArgs; final bool destructive; }`
  - `String? validateAiAction(AiAction a)` — returns error string if unknown action or a required arg is missing/null; `null` when valid.

Catalog (exact — 17 actions; `id` = target entity id; all date fields ISO 8601 strings):
- `create_assignment`: required `title, subject, dueDate`; optional `notes, status(pending|inProgress|done), reminderOffsetMinutes`
- `update_assignment`: required `id`; optional `title, subject, notes, dueDate, status, reminderOffsetMinutes`
- `delete_assignment`: required `id` — destructive
- `list_assignments`: required (none); optional `subject, dueFrom, dueTo, status`
- `create_event`: required `title, start, end, category(school|work|house|other)`; optional `description`
- `update_event`: required `id`; optional `title, start, end, category, description`
- `delete_event`: required `id` — destructive
- `list_events`: required `from, to`
- `create_card`: required `title`; optional `description, status(todo|inProgress|done), dueDate`
- `update_card`: required `id`; optional `title, description, status, dueDate`
- `move_card`: required `id, status`
- `delete_card`: required `id` — destructive
- `list_cards`: required (none); optional `status`
- `create_block`: required `title, start, end`; optional `description, isFocus`
- `update_block`: required `id`; optional `title, start, end, description, isFocus`
- `delete_block`: required `id` — destructive
- `list_blocks`: required (none); optional `from, to`

- [ ] **Step 1: Write the failing test** — cases: parse valid tool_call (`arguments` as JSON string) yields AiAction('create_assignment', {...}); parse fenced ```json {"action":"delete_card","args":{"id":"x"}}``` from surrounding prose; unknown action name → `ok == false`; missing required arg → `validateAiAction` returns non-null; `isDestructive('delete_card')` true, `isDestructive('create_card')` false; non-ISO date string passes parsing (validation is arg-presence only, per catalog) — document that ISO checking happens in handlers (Task 2).
- [ ] **Step 2: Run** `flutter test test/ai_action_test.dart` — Expected: FAIL (file/lib not found).
- [ ] **Step 3: Implement** per the Interfaces block. Parser is pure Dart (`dart:convert`), no Flutter imports.
- [ ] **Step 4: Run** `flutter test test/ai_action_test.dart` — Expected: PASS.
- [ ] **Step 5: Commit** `git commit -m "feat(chat): apply_action model, catalog, parser"`

### Task 2: Action handlers (execute against repositories)

**Files:**
- Create: `lib/features/chat/data/ai_actions/ai_action_handlers.dart`
- Test: `test/ai_action_handlers_test.dart`

**Interfaces:**
- Consumes: `AiAction`, `aiActionCatalog` (Task 1); repositories via `ref.read(assignmentRepositoryProvider)` / `scheduleRepositoryProvider` / `kanbanRepositoryProvider` / `timeBlockRepositoryProvider`.
- Produces (used by Tasks 4, 6):
  - `class AiActionResult { final bool ok; final String message; final Object? data; const AiActionResult.ok(this.message, {this.data}); const AiActionResult.err(this.message) : ok = false, data = null; }`
  - `Future<AiActionResult> executeAiAction(Ref ref, AiAction action)`

Behavior (exact):
- Mapping per catalog: assignment actions → `AssignmentRepository` (`createAssignment`, `updateAssignment` via load-by-id from `getAllAssignments()` then `copyWith` of provided fields, `deleteAssignment`, `getAllAssignments` filtered), events → `ScheduleRepository` (`getEventsForRange` for list), cards → `KanbanRepository` (`moveCard` = `KanbanStatus.values.byName(...)`), blocks → `TimeBlockRepository`.
- `status`/`category` args are enum names exactly as in Task 1 catalog (`AssignmentStatus.inProgress`, `KanbanStatus.todo`, `ScheduleCategory.school` — use `.values.byName`).
- `reminderOffsetMinutes` → `Duration(minutes: v)`.
- Missing entity id → `AiActionResult.err('No <type> with id <id>')`; `DateTime.tryParse` failure on any date arg → `AiActionResult.err('Invalid date "<v>" — use ISO 8601')`.
- `list_*` return `AiActionResult.ok('<n> results', data: [compact maps of the domain objects])` with maps containing id/title/dates/status (compact = only meaningful fields).
- After every mutation: `ref.invalidate` that domain's screen providers — `assignmentsScreenListProvider` equivalents: invalidate `assignmentControllerProvider`, `scheduleControllerProvider`, `kanbanControllerProvider`, `timeBlockControllerProvider` (these exist under `features/*/presentation/*_controller.dart`); if a named provider doesn't exist, invalidate the FutureProviders those controllers watch instead — implementer verifies names with grep.
- Test setup: `SharedPreferences.setMockInitialValues({})` + `ProviderContainer` reading the real `*RepositoryProvider`s (they use `LocalStore` → SharedPreferences).

- [ ] **Step 1: Write the failing test** — create_assignment → ok and readable via `getAllAssignments()`; update_assignment with only `{'id': ..., 'title': 'New'}` changes title, leaves dueDate; delete nonexistent id → ok:false; `move_card` changes status; invalid date `dueDate: 'next Tuesday'` → ok:false with message containing 'ISO'; list_events for an empty range returns ok with empty data.
- [ ] **Step 2: Run** `flutter test test/ai_action_handlers_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement** per Behavior. One handler per domain (private `_execAssignment`, `_execEvent`, `_execCard`, `_execBlock`) dispatched by `action` prefix.
- [ ] **Step 4: Run** `flutter test test/ai_action_handlers_test.dart` — Expected: PASS.
- [ ] **Step 5: Commit** `git commit -m "feat(chat): apply_action handlers over repositories"`

### Task 3: System prompt builder

**Files:**
- Create: `lib/features/chat/data/ai_actions/ai_system_prompt.dart`
- Test: `test/ai_system_prompt_test.dart`

**Interfaces:**
- Produces (used by Tasks 4, 6): `String buildAiSystemPrompt(DateTime today, {required bool nativeTools})`

Content (exact requirements): states today's date as `Today is <yyyy-MM-dd> (<weekday>)`; resolves relative dates ("next Tuesday") against it and requires ISO 8601 output; lists all 17 actions with their required/optional args and enum values (generate the list from `aiActionCatalog` so it can't drift); when `nativeTools == false`, adds the text-protocol instructions: reply with a fenced ```json block `{"action": "...", "args": {...}}` for each action, one at a time, then after seeing the result either the next block or a final plain-text answer; destructive-action note: deletions require user confirmation which the app handles.

- [ ] **Step 1: Write the failing test** — output contains `Today is 2026-12-23` for `DateTime(2026, 12, 23)`; contains all 17 action names; `nativeTools: false` output contains '```json'; `nativeTools: true` output does not.
- [ ] **Step 2: Run** `flutter test test/ai_system_prompt_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** — Expected: PASS.
- [ ] **Step 5: Commit** `git commit -m "feat(chat): AI system prompt with action catalog"`

### Task 4: Tool loop with confirmation gate

**Files:**
- Create: `lib/features/chat/data/ai_actions/ai_tool_loop.dart`
- Test: `test/ai_tool_loop_test.dart`

**Interfaces:**
- Consumes: `AiAction`, `parseActionFromToolCall`, `parseActionFromText`, `isDestructive`, `validateAiAction` (Task 1); `AiActionResult` (Task 2).
- Produces (used by Tasks 5, 6):

```dart
class AiRawResponse {
  final String text;              // assistant text content ('' if none)
  final AiAction? nativeAction;   // parsed from native tool_calls, null otherwise
  const AiRawResponse(this.text, {this.nativeAction});
}

abstract class AiConfirmationGate {
  Future<bool> confirm(AiAction action);
}

class AiToolLoop {
  AiToolLoop({required this.complete, required this.execute, required this.gate});
  final Future<AiRawResponse> Function(List<Map<String, dynamic>> messages, {required bool nativeTools}) complete;
  final Future<AiActionResult> Function(AiAction action) execute;
  final AiConfirmationGate gate;

  /// Returns the final assistant text.
  Future<String> run({
    required String userMessage,
    required List<Map<String, String>> history,   // 'role'+'content' string maps only
    required String systemPrompt,
    required bool nativeTools,
  });
}
```

Loop behavior (exact):
- Build `messages = [{'role':'system','content':systemPrompt}, ...history, {'role':'user','content':userMessage}]`; iterate max 5 times:
  - `resp = await complete(messages, nativeTools: nativeTools)`.
  - `action = resp.nativeAction ?? parseActionFromText(resp.text)`; if null → return `resp.text` (or, if text empty and it's not the first iteration, the last result summary `'Done.'`).
  - Invalid (`validateAiAction != null` or parse error): append `{'role':'assistant','content': <raw text or '[action]'>}` and `{'role':'user','content': 'Error: <msg>. Reply with a corrected action or a final answer.'}`; continue (counts as an iteration — this is the one repair retry semantics).
  - Destructive: `if (!await gate.confirm(action))` → append assistant + user `'User declined the deletion. Do not retry it. Answer normally.'` and continue.
  - Execute: `result = await execute(action)`. If `nativeAction != null`, append OpenAI format: assistant map with `tool_calls` echo plus `{'role':'tool','tool_call_id': <id from resp>, 'content': jsonEncode(result)}`; else append assistant text block + user `'Action result: <result.message>'`. Continue.
- After 5 iterations without a text reply: return `'I stopped after several actions to stay safe. Here is where things stand — ask me to continue.'`

- [ ] **Step 1: Write the failing test** — scripted fake `complete`/`execute`: (a) no action → text returned as-is; (b) valid non-destructive action then final text → executes once, returns final text, `execute` received the parsed AiAction; (c) malformed JSON then corrected action → repair path hit once then succeeds; (d) destructive + gate returns false → `execute` never called, final text returned; gate returns true → executes; (e) 6 scripted actions → stops at 5, returns the fallback sentence; (f) native path appends a `role:'tool'` message (assert via captured `complete` calls).
- [ ] **Step 2: Run** `flutter test test/ai_tool_loop_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement** per Loop behavior.
- [ ] **Step 4: Run** — Expected: PASS.
- [ ] **Step 5: Commit** `git commit -m "feat(chat): apply_action tool loop with confirmation gate"`

### Task 5: AIChatService raw completion (native tools + fallback)

**Files:**
- Modify: `lib/features/chat/data/ai_chat_service.dart` (add `completeRaw`; extend `sendOpenAiCompatibleMessage`'s request building — add a new function rather than changing its signature)
- Test: `test/ai_chat_service_raw_test.dart` (mock Dio per `test/ai_chat_service_preset_test.dart` pattern)

**Interfaces:**
- Consumes: `AiRawResponse`, `parseActionFromToolCall` (Task 1/4 types).
- Produces (used by Task 6):

```dart
// On AIChatService:
/// messages: full list incl. 'system' role and any 'tool' role entries.
/// OpenAI-compatible providers (openai, all presets, custom, openrouter, ollama):
///   POST /v1/chat/completions with tools:[applyActionTool] when nativeTools.
///   Returns text + nativeAction parsed from message.tool_calls.
/// Claude: POST /v1/messages with 'system' top-level param (messages must not
///   contain role 'system' — move it); tool exchanges appended as user text
///   'Action result: ...' style is NOT needed here: caller only ever sends
///   system/user/assistant pairs; loop's non-native path already does that.
/// Local: buildChatPrompt over (role, content) pairs.
Future<AiRawResponse> completeRaw(
  List<Map<String, dynamic>> messages, {
  required bool nativeTools,
});

// Top-level (used when nativeTools):
const Map<String, dynamic> applyActionTool = {
  'type': 'function',
  'function': {
    'name': 'apply_action',
    'description': 'Perform an action in LemonTrack: manage assignments, schedule events, kanban cards, and time blocks.',
    'parameters': {
      'type': 'object',
      'properties': {
        'action': {'type': 'string'},
        'args': {'type': 'object'},
      },
      'required': ['action', 'args'],
    },
  },
};
```

Behavior: for OpenAI-compatible providers, `tool_calls` presence → `nativeAction: parseActionFromToolCall(choices.first.message)`; `content` may be null → `text: ''`. Claude/local ignore `nativeTools` (prompt-based fallback comes from the system prompt). Throw for `nativeTools: true` on claude/local (loop never does this). Keep all existing methods untouched.

- [ ] **Step 1: Write the failing test** — mocked Dio: (a) preset provider with `nativeTools: true` sends body containing `tools` with `function.name == 'apply_action'` and system message included; (b) response with `tool_calls` yields `nativeAction != null` with parsed args; (c) plain response yields text and null action; (d) local engine path (existing mock engine pattern from `test/ai_chat_service_local_test.dart`) ignores nativeTools.
- [ ] **Step 2: Run** `flutter test test/ai_chat_service_raw_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** — Expected: PASS, and existing `flutter test test/ai_chat_service_preset_test.dart test/ai_chat_service_local_test.dart` still PASS (no regressions to signatures).
- [ ] **Step 5: Commit** `git commit -m "feat(chat): completeRaw with native apply_action tool support"`

### Task 6: Wire into chat send + confirmation UI

**Files:**
- Modify: `lib/features/chat/data/local/chat_repository_local.dart` (send flow)
- Create: `lib/features/chat/presentation/pending_action.dart`
- Modify: `lib/features/chat/presentation/chat_screen.dart` (confirmation bar)
- Test: `test/chat_tool_wiring_test.dart`

**Interfaces:**
- Consumes: `AiToolLoop`, `AiConfirmationGate` (Task 4), `executeAiAction` (Task 2), `buildAiSystemPrompt` (Task 3), `completeRaw` (Task 5), `AiAction` (Task 1).
- Produces:
  - In `pending_action.dart` (StateNotifier so both `Ref` and `WidgetRef` callers work, and tests can use a bare `ProviderContainer`):
  ```dart
  class PendingAiAction {
    final String threadId;
    final AiAction action;
    final String summary; // human-readable, e.g. "Delete assignment 'Biology lab' due Fri?"
    const PendingAiAction({required this.threadId, required this.action, required this.summary});
  }

  class PendingAiActionController extends StateNotifier<PendingAiAction?> {
    PendingAiActionController() : super(null);
    /// Gate side: stores the action and completes when resolved.
    Future<bool> request(PendingAiAction action);
    /// UI side: resolves the pending action; [confirmed] true lets the loop
    /// run it. No-op when nothing pending.
    void resolve(bool confirmed);
  }
  final pendingAiActionProvider =
      StateNotifierProvider<PendingAiActionController, PendingAiAction?>((ref) => PendingAiActionController());
  ```
  - In `chat_repository_local.dart`: `nativeTools =` provider is openai/custom/openrouter/ollama or a preset (i.e. not claude, not local). The gate implementation calls `request(...)` and awaits its bool. Summary built as `'Delete <kind> "<title>"?'` from args (`title` arg or looked-up entity title).
- Behavior: `sendMessage` builds the loop as in Task 4's signature and calls it instead of `service.sendMessage(...)`; final text saved as the assistant reply (existing persistence code unchanged — only the call site changes). Any loop exception → existing `Error: ...` fallback text. A new user message while pending → clears pending (first line of `sendMessage`).

- [ ] **Step 1: Write the failing test** — with mocked Dio returning a scripted `apply_action` `delete_assignment` tool_call then a final text: (a) first send stores reply and exposes `pendingAiActionProvider` non-null; (b) no assignment was deleted (repo untouched until confirm); (c) `resolvePendingAiAction(confirmed: true)` deletes it and the loop's follow-up text gets persisted as a second assistant message; (d) `confirmed: false` leaves data intact and persists the declined reply; (e) history persisted to `LocalStore` contains only roles user/assistant (no 'tool'/'system').
- [ ] **Step 2: Run** `flutter test test/chat_tool_wiring_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement** pending_action.dart, then the repository wiring, then the chat screen bar: listen to `pendingAiActionProvider`, when non-null and `threadId` matches, render a bar above `ChatInputBar` with `summary` text + Confirm (filled) / Cancel (outlined) buttons calling `ref.read(pendingAiActionProvider.notifier).resolve(...)`. Also add a `ref.listen` reset so a pending action for another thread is not shown.
- [ ] **Step 4: Run** — Expected: PASS, plus `flutter test test/home_send_guard_test.dart` still PASS.
- [ ] **Step 5: Commit** `git commit -m "feat(chat): wire apply_action loop into send with destructive-action confirmation"`

### Task 7: Full verification

**Files:** none (verification only)

- [ ] **Step 1: Run** `flutter analyze` — Expected: no new warnings in changed files (pre-existing `analyze*.out` baseline aside).
- [ ] **Step 2: Run** `flutter test` (whole suite) — Expected: PASS; if a pre-existing test breaks, fix the regression in this branch's code, not the test's expectations about tool behavior.
- [ ] **Step 3: Manual smoke** (if a device/emulator is available): chat "What's due this week?" with a cloud provider → list result summarized; "delete <some assignment>" → confirmation bar appears; Cancel → nothing deleted. Note results in the commit message of the final commit.
- [ ] **Step 4: Commit** any leftovers `git commit -m "chore(chat): tool calling verification pass"`
