# Assistant Tool Layer Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give the chat assistant the ability to read and change the user's schedule events, time blocks and kanban cards through locally executed tools.

**Architecture:** Tools are small classes with a JSON-schema parameter block; they run against the existing repositories through a plain `ToolContext`. `AssistantLoop` drives the model: send definitions, execute requested tools, feed results back, cap the rounds. `AIChatService` gains one method that speaks native tool calling for OpenAI-compatible providers and Claude. `LocalChatRepository` delegates its model call to the loop and stores a short trace on the assistant message.

**Tech Stack:** Flutter, Dart 3.11, flutter_riverpod 2.5, dio 5, uuid 4, shared_preferences (LocalStore), flutter_test.

**Spec:** `docs/superpowers/specs/2026-12-16-assistant-tool-layer-design.md`

## Global Constraints

- No new dependencies; `pubspec.yaml` stays unchanged.
- All tool execution is local. The only network traffic is the existing model-provider calls.
- v1 exposes no delete tools.
- Per user message: at most 6 model round-trips and 10 tool executions.
- Tools never throw: failures are returned as `ToolResult.failure`.
- Existing tests (`test/routes_smoke_test.dart`, `test/theme_smoke_test.dart`, `test/timeline_layout_test.dart`) must keep passing.
- No streaming; replies stay non-streaming as today.
- Follow the existing repository pattern for storage: `LocalStore` JSON in the live path; the Isar schema is untouched.

## Review Focus

1. Malformed arguments from the model (invalid JSON, wrong types) - expected: a failed tool result, the loop continues, the chat still answers.
2. Invented or stale entity ids in update/link calls - expected: a clear failure, the loop continues, nothing silently overwritten.
3. A provider/model that rejects tool definitions - expected: the first round falls back to plain chat and the user still gets a reply.
4. A batch where one call fails or the execution cap is reached - expected: every call still gets a tool result so the next model request stays valid.
5. Relative dates and reversed ranges ("tomorrow", "8-7pm") - expected: the prompt carries the current date-time and the tools reject `end <= start`.

---

### Task 1: Tool contract and registry

**Files:**
- Create: `lib/features/chat/tools/assistant_tool.dart`
- Create: `lib/features/chat/tools/tool_registry.dart`
- Test: `test/tools/tool_contract_test.dart`

**Interfaces:**
- Consumes: `ScheduleRepository`, `TimeBlockRepository`, `KanbanRepository` (`lib/features/{schedule,timeblock,kanban}/data/*_repository.dart`).
- Produces: `ToolResult`, `ToolSchema`, `ToolContext`, `AssistantTool`, `ToolRegistry`, `formatWhen(DateTime)` - every later task uses these names.

- [ ] **Step 1: Write the failing test**

`test/tools/tool_contract_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/tools/assistant_tool.dart';
import 'package:lemontrackai/features/chat/tools/tool_registry.dart';

class _EchoTool extends AssistantTool {
  @override
  String get name => 'echo';
  @override
  String get description => 'Echoes its input';
  @override
  Map<String, dynamic> get parameters => {
        'type': 'object',
        'properties': {'value': {'type': 'string'}},
        'required': ['value'],
      };
  @override
  bool get mutatesData => false;
  @override
  Future<ToolResult> execute(ToolContext context, Map<String, dynamic> args) async =>
      ToolResult.success('echoed ${args['value']}', {'value': args['value']});
}

void main() {
  test('ToolResult.toJson carries success data and failure errors', () {
    expect(ToolResult.success('done', {'id': 'a'}).toJson(),
        {'ok': true, 'summary': 'done', 'data': {'id': 'a'}});
    expect(ToolResult.failure('bad id').toJson(),
        {'ok': false, 'error': 'bad id'});
  });

  test('registry looks tools up by name and exposes schemas', () {
    final registry = ToolRegistry([_EchoTool()]);
    expect(registry.byName('echo')!.name, 'echo');
    expect(registry.byName('missing'), isNull);
    expect(registry.schemas.single.parameters['required'], ['value']);
  });

  test('formatWhen prints a sortable local date-time', () {
    expect(formatWhen(DateTime(2026, 12, 16, 9, 5)), '2026-12-16 09:05');
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/tools/tool_contract_test.dart`
Expected: FAIL - `assistant_tool.dart` does not exist.

- [ ] **Step 3: Implement the contract**

`lib/features/chat/tools/assistant_tool.dart`:

```dart
import '../../kanban/data/kanban_repository.dart';
import '../../schedule/data/schedule_repository.dart';
import '../../timeblock/data/time_block_repository.dart';

class ToolResult {
  const ToolResult._({required this.ok, required this.summary, this.data, this.error});

  factory ToolResult.success(String summary, [Map<String, dynamic>? data]) =>
      ToolResult._(ok: true, summary: summary, data: data);
  factory ToolResult.failure(String error) =>
      ToolResult._(ok: false, summary: error, error: error);

  final bool ok;
  final String summary;
  final Map<String, dynamic>? data;
  final String? error;

  Map<String, dynamic> toJson() => ok
      ? {'ok': true, 'summary': summary, if (data != null) 'data': data}
      : {'ok': false, 'error': error};
}

class ToolSchema {
  const ToolSchema({required this.name, required this.description, required this.parameters});
  final String name;
  final String description;
  final Map<String, dynamic> parameters;
}

class ToolContext {
  const ToolContext({required this.schedule, required this.timeBlocks, required this.kanban});
  final ScheduleRepository schedule;
  final TimeBlockRepository timeBlocks;
  final KanbanRepository kanban;
}

abstract class AssistantTool {
  const AssistantTool();
  String get name;
  String get description;
  Map<String, dynamic> get parameters;
  bool get mutatesData;
  Future<ToolResult> execute(ToolContext context, Map<String, dynamic> args);
  ToolSchema get schema =>
      ToolSchema(name: name, description: description, parameters: parameters);
}

String formatWhen(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)} '
    '${_two(d.hour)}:${_two(d.minute)}';

String _two(int n) => n.toString().padLeft(2, '0');
```

`lib/features/chat/tools/tool_registry.dart`:

```dart
import 'assistant_tool.dart';

class ToolRegistry {
  ToolRegistry(List<AssistantTool> tools)
      : _byName = {for (final t in tools) t.name: t};

  final Map<String, AssistantTool> _byName;

  List<AssistantTool> get tools => _byName.values.toList(growable: false);
  List<ToolSchema> get schemas => tools.map((t) => t.schema).toList(growable: false);
  AssistantTool? byName(String name) => _byName[name];
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/tools/tool_contract_test.dart`
Expected: PASS (3 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/features/chat/tools/assistant_tool.dart lib/features/chat/tools/tool_registry.dart test/tools/tool_contract_test.dart
git commit -m "feat: assistant tool contract and registry"
```

---

### Task 2: Argument and date helpers

**Files:**
- Create: `lib/features/chat/tools/args.dart`
- Test: `test/tools/args_test.dart`

**Interfaces:**
- Produces: `ToolArgumentException`, `requireString`, `optionalString`, `requireDate`, `optionalDate`, `optionalBool`, `enumByName`, `dateKey` - used by every tool task.

- [ ] **Step 1: Write the failing test**

`test/tools/args_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/tools/args.dart';

enum _Color { red, green }

void main() {
  test('requireString trims and rejects empty values', () {
    expect(requireString({'title': '  Study '}, 'title'), 'Study');
    expect(() => requireString({'title': '   '}, 'title'),
        throwsA(isA<ToolArgumentException>()));
    expect(() => requireString({}, 'title'),
        throwsA(predicate((e) => e.toString().contains('title'))));
  });

  test('requireDate parses ISO-8601 and rejects garbage', () {
    expect(requireDate({'start': '2026-12-16T10:00:00'}, 'start'),
        DateTime(2026, 12, 16, 10));
    expect(() => requireDate({'start': 'tomorrow'}, 'start'),
        throwsA(isA<ToolArgumentException>()));
  });

  test('optional helpers fall back instead of throwing', () {
    expect(optionalString({}, 'note'), isNull);
    expect(optionalDate({}, 'due'), isNull);
    expect(optionalBool({'is_focus': true}, 'is_focus'), isTrue);
    expect(optionalBool({}, 'is_focus'), isFalse);
    expect(enumByName(_Color.values, 'green', _Color.red), _Color.green);
    expect(enumByName(_Color.values, 'nope', _Color.red), _Color.red);
  });

  test('dateKey is stable and sortable', () {
    expect(dateKey(DateTime(2026, 1, 5)), '2026-01-05');
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/tools/args_test.dart`
Expected: FAIL - `args.dart` does not exist.

- [ ] **Step 3: Implement the helpers**

`lib/features/chat/tools/args.dart`:

```dart
class ToolArgumentException implements Exception {
  ToolArgumentException(this.message);
  final String message;
  @override
  String toString() => message;
}

String? optionalString(Map<String, dynamic> args, String key) {
  final value = args[key];
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

String requireString(Map<String, dynamic> args, String key) {
  final value = optionalString(args, key);
  if (value == null) throw ToolArgumentException('$key is required');
  return value;
}

DateTime requireDate(Map<String, dynamic> args, String key) {
  final value = optionalString(args, key);
  if (value == null) throw ToolArgumentException('$key is required (ISO-8601)');
  final parsed = DateTime.tryParse(value);
  if (parsed == null) {
    throw ToolArgumentException('$key must be ISO-8601, got "$value"');
  }
  return parsed;
}

DateTime? optionalDate(Map<String, dynamic> args, String key) =>
    optionalString(args, key) == null ? null : requireDate(args, key);

bool optionalBool(Map<String, dynamic> args, String key) => args[key] == true;

T enumByName<T extends Enum>(List<T> values, String? name, T fallback) {
  for (final value in values) {
    if (value.name == name) return value;
  }
  return fallback;
}

String dateKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/tools/args_test.dart`
Expected: PASS (4 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/features/chat/tools/args.dart test/tools/args_test.dart
git commit -m "feat: tool argument helpers"
```

---

### Task 3: Read tools

**Files:**
- Create: `lib/features/chat/tools/read_tools.dart`
- Test: `test/tools/fake_repositories.dart` (shared fakes, also used by Tasks 4-6)
- Test: `test/tools/read_tools_test.dart`

**Interfaces:**
- Consumes: `AssistantTool`, `ToolContext`, `ToolResult`, `formatWhen`, `optionalString`, `requireDate`, `dateKey` (Tasks 1-2).
- Produces: `GetDayOverviewTool` (name `get_day_overview`), `GetWeekStatsTool` (name `get_week_stats`); `FakeScheduleRepository`, `FakeTimeBlockRepository`, `FakeKanbanRepository`, `toolContext(...)` in the test fakes file.

- [ ] **Step 1: Write the shared fakes**

`test/tools/fake_repositories.dart` - in-memory implementations of the three repository interfaces. Each fake keeps a public `List` field and implements every interface method by delegating to it (`create` adds and returns, `update` replaces by id, `delete` removes by id, `getAll` returns `List.of(items)`). Range/day queries filter with the same overlap rule the local repositories use (`start.isBefore(end) && end.isAfter(start)`). Add:

```dart
ToolContext toolContext({
  FakeScheduleRepository? schedule,
  FakeTimeBlockRepository? timeBlocks,
  FakeKanbanRepository? kanban,
}) =>
    ToolContext(
      schedule: schedule ?? FakeScheduleRepository(),
      timeBlocks: timeBlocks ?? FakeTimeBlockRepository(),
      kanban: kanban ?? FakeKanbanRepository(),
    );
```

- [ ] **Step 2: Write the failing test**

`test/tools/read_tools_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/tools/read_tools.dart';
import 'package:lemontrackai/features/kanban/domain/kanban_card.dart';
import 'package:lemontrackai/features/schedule/domain/schedule_event.dart';
import 'package:lemontrackai/features/timeblock/domain/time_block.dart';

import 'fake_repositories.dart';

void main() {
  test('get_day_overview returns ids for events, blocks and due cards', () async {
    final schedule = FakeScheduleRepository()
      ..items.add(ScheduleEvent(
          id: 'e1', title: 'Class', start: DateTime(2026, 12, 16, 9),
          end: DateTime(2026, 12, 16, 10), category: ScheduleCategory.school));
    final blocks = FakeTimeBlockRepository()
      ..items.add(TimeBlock(
          id: 'b1', title: 'Study', start: DateTime(2026, 12, 16, 10),
          end: DateTime(2026, 12, 16, 12)));
    final kanban = FakeKanbanRepository()
      ..items.add(KanbanCard(
          id: 'k1', title: 'Essay', status: KanbanStatus.todo,
          dueDate: DateTime(2026, 12, 16)));

    final result = await GetDayOverviewTool().execute(
      toolContext(schedule: schedule, timeBlocks: blocks, kanban: kanban),
      {'date': '2026-12-16'},
    );

    expect(result.ok, isTrue);
    expect((result.data!['events'] as List).single['id'], 'e1');
    expect((result.data!['time_blocks'] as List).single['id'], 'b1');
    expect((result.data!['cards_due'] as List).single['id'], 'k1');
  });

  test('get_week_stats sums focus minutes per day and event minutes per category', () async {
    final blocks = FakeTimeBlockRepository()
      ..items.add(TimeBlock(
          id: 'b1', title: 'Focus', start: DateTime(2026, 12, 16, 10),
          end: DateTime(2026, 12, 16, 11), isFocus: true))
      ..items.add(TimeBlock(
          id: 'b2', title: 'Admin', start: DateTime(2026, 12, 16, 11),
          end: DateTime(2026, 12, 16, 12)));
    final schedule = FakeScheduleRepository()
      ..items.add(ScheduleEvent(
          id: 'e1', title: 'Work', start: DateTime(2026, 12, 16, 9),
          end: DateTime(2026, 12, 16, 10), category: ScheduleCategory.work));

    final result = await GetWeekStatsTool().execute(
      toolContext(schedule: schedule, timeBlocks: blocks),
      {'start_date': '2026-12-16'},
    );

    expect(result.ok, isTrue);
    final day = (result.data!['days'] as List).first as Map;
    expect(day['focus_minutes'], 60);
    expect(day['block_minutes'], 120);
    expect(result.data!['event_minutes_by_category'], {'work': 60});
  });
}
```

- [ ] **Step 3: Run test to verify it fails**

Run: `flutter test test/tools/read_tools_test.dart`
Expected: FAIL - `read_tools.dart` does not exist.

- [ ] **Step 4: Implement the read tools**

`lib/features/chat/tools/read_tools.dart`:

- `GetDayOverviewTool.get name => 'get_day_overview'`; parameters: one optional `date` string ("ISO-8601 date, defaults to today"). Execute: resolve the day (now when absent), call `context.schedule.getEventsForDay(day)`, `context.timeBlocks.getBlocksForDay(day)`, and filter `context.kanban.getAllCards()` to cards whose `dueDate` falls on the same calendar day. Return `ToolResult.success` with data keys `date`, `events` (`id,title,start,end,category`), `time_blocks` (`id,title,start,end,is_focus,linked_task_id`) and `cards_due` (`id,title,status`), using `formatWhen` for times.
- `GetWeekStatsTool.get name => 'get_week_stats'`; parameters: one optional `start_date` string. Execute: start = parsed date at midnight or today; end = start + 7 days. Call `getBlocksForRange` and `getEventsForRange`. Build one entry per day (`dateKey`) with `focus_minutes` and `block_minutes` (attribute a block to the day of its start, skip non-positive durations), and `event_minutes_by_category` from event durations. Return `ToolResult.success` with `start`, `days`, `event_minutes_by_category`.
- Both `mutatesData => false`. Wrap each body in `try { ... } on ToolArgumentException catch (e) { return ToolResult.failure(e.message); }`.

- [ ] **Step 5: Run test to verify it passes**

Run: `flutter test test/tools/read_tools_test.dart`
Expected: PASS (2 tests).

- [ ] **Step 6: Commit**

```bash
git add lib/features/chat/tools/read_tools.dart test/tools/fake_repositories.dart test/tools/read_tools_test.dart
git commit -m "feat: read tools for day overview and week stats"
```

---

### Task 4: Schedule write tools

**Files:**
- Create: `lib/features/chat/tools/schedule_tools.dart`
- Test: `test/tools/schedule_tools_test.dart`

**Interfaces:**
- Consumes: Task 1-3 contract and fakes; `ScheduleEvent copyWith`, `ScheduleRepository.createEvent/updateEvent/getAllEvents`.
- Produces: `CreateEventTool` (name `create_event`), `UpdateEventTool` (name `update_event`).

- [ ] **Step 1: Write the failing test**

`test/tools/schedule_tools_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/tools/schedule_tools.dart';
import 'package:lemontrackai/features/schedule/domain/schedule_event.dart';

import 'fake_repositories.dart';

void main() {
  test('create_event saves an event and returns its id', () async {
    final schedule = FakeScheduleRepository();
    final result = await CreateEventTool().execute(toolContext(schedule: schedule), {
      'title': 'Study',
      'start': '2026-12-16T10:00:00',
      'end': '2026-12-16T11:00:00',
      'category': 'school',
    });

    expect(result.ok, isTrue);
    expect(schedule.items.single.title, 'Study');
    expect(schedule.items.single.category, ScheduleCategory.school);
    expect(result.data!['id'], schedule.items.single.id);
  });

  test('create_event rejects a reversed time range', () async {
    final result = await CreateEventTool().execute(toolContext(), {
      'title': 'Study',
      'start': '2026-12-16T11:00:00',
      'end': '2026-12-16T10:00:00',
    });

    expect(result.ok, isFalse);
    expect(result.error, contains('end'));
  });

  test('update_event changes the named fields of an existing event', () async {
    final schedule = FakeScheduleRepository()
      ..items.add(ScheduleEvent(
          id: 'e1', title: 'Old', start: DateTime(2026, 12, 16, 9),
          end: DateTime(2026, 12, 16, 10), category: ScheduleCategory.other));

    final result = await UpdateEventTool().execute(toolContext(schedule: schedule),
        {'id': 'e1', 'title': 'New', 'start': '2026-12-16T09:30:00'});

    expect(result.ok, isTrue);
    expect(schedule.items.single.title, 'New');
    expect(schedule.items.single.start, DateTime(2026, 12, 16, 9, 30));
    expect(schedule.items.single.end, DateTime(2026, 12, 16, 10));
  });

  test('update_event fails clearly for an invented id', () async {
    final result = await UpdateEventTool()
        .execute(toolContext(), {'id': 'nope', 'title': 'x'});

    expect(result.ok, isFalse);
    expect(result.error, contains('nope'));
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/tools/schedule_tools_test.dart`
Expected: FAIL - `schedule_tools.dart` does not exist.

- [ ] **Step 3: Implement the tools**

`lib/features/chat/tools/schedule_tools.dart`:

- `CreateEventTool` - parameters: `title` (string, required), `start`, `end` (ISO-8601 strings, required), `category` (enum `school|work|house|other`), `description` (string). Execute: parse with `requireString`/`requireDate`; reject `!end.isAfter(start)` with `ToolResult.failure('end must be after start')`; `ScheduleCategory` via `enumByName(ScheduleCategory.values, args['category'] as String?, ScheduleCategory.other)`; build `ScheduleEvent(id: const Uuid().v4(), ...)`; `await context.schedule.createEvent(event)`; return `ToolResult.success("Created event '${event.title}' ${formatWhen(...)}-...", {'id': event.id, ...})`.
- `UpdateEventTool` - parameters: `id` (required), plus optional `title`, `start`, `end`, `category`, `description`. Execute: `id = requireString`; `events = await context.schedule.getAllEvents()`; find by id with `events.where(...).firstOrNull`; if null return `ToolResult.failure('No event with id "$id"')`; resolve optional fields; validate the resulting range (`end.isAfter(start)`); `updated = event.copyWith(...)`; `await context.schedule.updateEvent(updated)`; success summary with the id.
- `mutatesData => true` for both; catch `ToolArgumentException` and return `ToolResult.failure(e.message)`.

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/tools/schedule_tools_test.dart`
Expected: PASS (4 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/features/chat/tools/schedule_tools.dart test/tools/schedule_tools_test.dart
git commit -m "feat: schedule tools for the assistant"
```

---

### Task 5: Time block write tools

**Files:**
- Create: `lib/features/chat/tools/time_block_tools.dart`
- Test: `test/tools/time_block_tools_test.dart`

**Interfaces:**
- Consumes: Tasks 1-3; `TimeBlock copyWith`, `TimeBlockRepository.createBlock/updateBlock/getAllBlocks`.
- Produces: `CreateTimeBlockTool` (name `create_time_block`), `UpdateTimeBlockTool` (name `update_time_block`).

- [ ] **Step 1: Write the failing test**

`test/tools/time_block_tools_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/tools/time_block_tools.dart';
import 'package:lemontrackai/features/timeblock/domain/time_block.dart';

import 'fake_repositories.dart';

void main() {
  test('create_time_block saves a focus block', () async {
    final blocks = FakeTimeBlockRepository();
    final result = await CreateTimeBlockTool().execute(toolContext(timeBlocks: blocks), {
      'title': 'Deep work',
      'start': '2026-12-16T13:00:00',
      'end': '2026-12-16T15:00:00',
      'is_focus': true,
    });

    expect(result.ok, isTrue);
    expect(blocks.items.single.isFocus, isTrue);
    expect(result.data!['id'], blocks.items.single.id);
  });

  test('create_time_block rejects a reversed range', () async {
    final result = await CreateTimeBlockTool().execute(toolContext(), {
      'title': 'x',
      'start': '2026-12-16T15:00:00',
      'end': '2026-12-16T13:00:00',
    });
    expect(result.ok, isFalse);
  });

  test('update_time_block moves and renames a block', () async {
    final blocks = FakeTimeBlockRepository()
      ..items.add(TimeBlock(
          id: 'b1', title: 'Old', start: DateTime(2026, 12, 16, 9),
          end: DateTime(2026, 12, 16, 10)));

    final result = await UpdateTimeBlockTool().execute(toolContext(timeBlocks: blocks),
        {'id': 'b1', 'title': 'New', 'end': '2026-12-16T11:00:00'});

    expect(result.ok, isTrue);
    expect(blocks.items.single.title, 'New');
    expect(blocks.items.single.end, DateTime(2026, 12, 16, 11));
  });

  test('update_time_block fails for an invented id', () async {
    final result = await UpdateTimeBlockTool()
        .execute(toolContext(), {'id': 'missing', 'title': 'x'});
    expect(result.ok, isFalse);
    expect(result.error, contains('missing'));
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/tools/time_block_tools_test.dart`
Expected: FAIL - `time_block_tools.dart` does not exist.

- [ ] **Step 3: Implement the tools**

Mirror Task 4 with `TimeBlock`: `create_time_block` (`title`, `start`, `end` required; `is_focus` bool; `description`), `update_time_block` (`id` required; optional `title`, `start`, `end`, `is_focus`, `description`). Range validation is the same `end must be after start`. Both `mutatesData => true`.

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/tools/time_block_tools_test.dart`
Expected: PASS (4 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/features/chat/tools/time_block_tools.dart test/tools/time_block_tools_test.dart
git commit -m "feat: time block tools for the assistant"
```

---

### Task 6: Kanban write tools and linking

**Files:**
- Create: `lib/features/chat/tools/kanban_tools.dart`
- Test: `test/tools/kanban_tools_test.dart`

**Interfaces:**
- Consumes: Tasks 1-3; `KanbanCard copyWith`, `KanbanRepository.createCard/updateCard/getAllCards`, `TimeBlockRepository.updateBlock/getAllBlocks`.
- Produces: `CreateCardTool` (name `create_card`), `UpdateCardTool` (name `update_card`), `LinkCardToBlockTool` (name `link_card_to_block`).

- [ ] **Step 1: Write the failing test**

`test/tools/kanban_tools_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/tools/kanban_tools.dart';
import 'package:lemontrackai/features/kanban/domain/kanban_card.dart';
import 'package:lemontrackai/features/timeblock/domain/time_block.dart';

import 'fake_repositories.dart';

void main() {
  test('create_card appends a card with the next order in its column', () async {
    final kanban = FakeKanbanRepository()
      ..items.add(KanbanCard(id: 'k1', title: 'One', status: KanbanStatus.todo, order: 3));
    final result = await CreateCardTool().execute(toolContext(kanban: kanban),
        {'title': 'Two', 'status': 'todo'});

    expect(result.ok, isTrue);
    final created = kanban.items.firstWhere((c) => c.title == 'Two');
    expect(created.order, 4);
    expect(result.data!['id'], created.id);
  });

  test('update_card moves a card between columns', () async {
    final kanban = FakeKanbanRepository()
      ..items.add(KanbanCard(id: 'k1', title: 'One', status: KanbanStatus.todo));
    final result = await UpdateCardTool().execute(toolContext(kanban: kanban),
        {'id': 'k1', 'status': 'inProgress', 'title': 'Renamed'});

    expect(result.ok, isTrue);
    expect(kanban.items.single.status, KanbanStatus.inProgress);
    expect(kanban.items.single.title, 'Renamed');
  });

  test('link_card_to_block mirrors the link on both sides', () async {
    final kanban = FakeKanbanRepository()
      ..items.add(KanbanCard(id: 'k1', title: 'One', status: KanbanStatus.todo));
    final blocks = FakeTimeBlockRepository()
      ..items.add(TimeBlock(
          id: 'b1', title: 'Work', start: DateTime(2026, 12, 16, 9),
          end: DateTime(2026, 12, 16, 10)));

    final result = await LinkCardToBlockTool().execute(
        toolContext(kanban: kanban, timeBlocks: blocks),
        {'card_id': 'k1', 'block_id': 'b1'});

    expect(result.ok, isTrue);
    expect(kanban.items.single.linkedTimeBlockId, 'b1');
    expect(blocks.items.single.linkedTaskId, 'k1');
  });

  test('link_card_to_block fails when either side is missing', () async {
    final result = await LinkCardToBlockTool()
        .execute(toolContext(), {'card_id': 'k1', 'block_id': 'b1'});
    expect(result.ok, isFalse);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/tools/kanban_tools_test.dart`
Expected: FAIL - `kanban_tools.dart` does not exist.

- [ ] **Step 3: Implement the tools**

- `create_card` - parameters `title` (required), `status` (enum `todo|inProgress|done`), `due_date` (ISO-8601), `description`. Order = highest order in the same status + 1 (fold from -1).
- `update_card` - `id` required; optional `title`, `status`, `due_date`, `description`; find with `getAllCards`, fail with `No card with id "$id"` when absent, `copyWith`, `updateCard`.
- `link_card_to_block` - `card_id`, `block_id` required; both must exist (`getAllCards`, `getAllBlocks`); then `updateCard(card.copyWith(linkedTimeBlockId: blockId))` and `updateBlock(block.copyWith(linkedTaskId: cardId))`; summary mentions both titles.
- All three `mutatesData => true`; catch `ToolArgumentException`.

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/tools/kanban_tools_test.dart`
Expected: PASS (4 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/features/chat/tools/kanban_tools.dart test/tools/kanban_tools_test.dart
git commit -m "feat: kanban tools and card-block linking"
```

---

### Task 7: Assistant providers and default registry

**Files:**
- Create: `lib/providers/assistant_providers.dart`
- Test: `test/tools/tool_registry_test.dart`

**Interfaces:**
- Consumes: all nine tool classes (Tasks 3-6), `scheduleRepositoryProvider`, `timeBlockRepositoryProvider`, `kanbanRepositoryProvider` (`lib/providers/repository_providers.dart`).
- Produces: `toolContextProvider`, `toolRegistryProvider` - the loop reads both.

- [ ] **Step 1: Write the failing test**

`test/tools/tool_registry_test.dart`:

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/tools/kanban_tools.dart';
import 'package:lemontrackai/features/chat/tools/read_tools.dart';
import 'package:lemontrackai/features/chat/tools/schedule_tools.dart';
import 'package:lemontrackai/features/chat/tools/time_block_tools.dart';
import 'package:lemontrackai/providers/assistant_providers.dart';

void main() {
  test('default registry exposes the nine v1 tools', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final registry = container.read(toolRegistryProvider);

    expect(registry.tools, hasLength(9));
    expect(registry.byName('get_day_overview'), isA<GetDayOverviewTool>());
    expect(registry.byName('get_week_stats'), isA<GetWeekStatsTool>());
    expect(registry.byName('create_event'), isA<CreateEventTool>());
    expect(registry.byName('update_event'), isA<UpdateEventTool>());
    expect(registry.byName('create_time_block'), isA<CreateTimeBlockTool>());
    expect(registry.byName('update_time_block'), isA<UpdateTimeBlockTool>());
    expect(registry.byName('create_card'), isA<CreateCardTool>());
    expect(registry.byName('update_card'), isA<UpdateCardTool>());
    expect(registry.byName('link_card_to_block'), isA<LinkCardToBlockTool>());
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/tools/tool_registry_test.dart`
Expected: FAIL - `assistant_providers.dart` does not exist.

- [ ] **Step 3: Implement the providers**

`lib/providers/assistant_providers.dart`:

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/chat/tools/assistant_tool.dart';
import '../features/chat/tools/kanban_tools.dart';
import '../features/chat/tools/read_tools.dart';
import '../features/chat/tools/schedule_tools.dart';
import '../features/chat/tools/time_block_tools.dart';
import '../features/chat/tools/tool_registry.dart';
import 'repository_providers.dart';

final toolContextProvider = Provider<ToolContext>((ref) => ToolContext(
      schedule: ref.watch(scheduleRepositoryProvider),
      timeBlocks: ref.watch(timeBlockRepositoryProvider),
      kanban: ref.watch(kanbanRepositoryProvider),
    ));

final toolRegistryProvider = Provider<ToolRegistry>((ref) => ToolRegistry([
      GetDayOverviewTool(),
      GetWeekStatsTool(),
      CreateEventTool(),
      UpdateEventTool(),
      CreateTimeBlockTool(),
      UpdateTimeBlockTool(),
      CreateCardTool(),
      UpdateCardTool(),
      LinkCardToBlockTool(),
    ]));
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/tools/tool_registry_test.dart`
Expected: PASS (1 test).

- [ ] **Step 5: Commit**

```bash
git add lib/providers/assistant_providers.dart test/tools/tool_registry_test.dart
git commit -m "feat: assistant tool providers"
```

---

### Task 8: Model reply types and client interface

**Files:**
- Create: `lib/features/chat/application/model_reply.dart`
- Test: `test/chat/model_reply_test.dart`

**Interfaces:**
- Consumes: `ToolSchema` (Task 1).
- Produces: `ModelReply` (sealed), `TextModelReply`, `ToolCallsModelReply`, `ToolCall`, `ModelClient`, `ToolsUnsupportedException` - consumed by Tasks 9-12.

- [ ] **Step 1: Write the failing test**

`test/chat/model_reply_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/application/model_reply.dart';

void main() {
  test('ToolCallsModelReply is a ModelReply carrying calls and raw content', () {
    final reply = ToolCallsModelReply(
      calls: [const ToolCall(id: 'c1', name: 'create_event', argumentsJson: '{}')],
      rawAssistantContent: const [
        {'id': 'c1'}
      ],
      text: 'On it',
    );
    expect(reply, isA<ModelReply>());
    expect(reply.calls.single.name, 'create_event');
    expect(reply.text, 'On it');
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/chat/model_reply_test.dart`
Expected: FAIL - `model_reply.dart` does not exist.

- [ ] **Step 3: Define the types**

`lib/features/chat/application/model_reply.dart`:

```dart
import '../tools/assistant_tool.dart';

sealed class ModelReply {
  const ModelReply();
}

class TextModelReply extends ModelReply {
  const TextModelReply(this.text);
  final String text;
}

class ToolCall {
  const ToolCall({required this.id, required this.name, required this.argumentsJson});
  final String id;
  final String name;
  final String argumentsJson;
}

class ToolCallsModelReply extends ModelReply {
  const ToolCallsModelReply({
    required this.calls,
    required this.rawAssistantContent,
    this.text,
  });
  final List<ToolCall> calls;
  /// Provider-shaped assistant content replayed verbatim on the next request.
  final Object rawAssistantContent;
  final String? text;
}

abstract class ModelClient {
  Future<ModelReply> sendWithTools({
    required List<Map<String, dynamic>> messages,
    required List<ToolSchema> tools,
  });
}

class ToolsUnsupportedException implements Exception {
  ToolsUnsupportedException(this.statusCode, this.body);
  final int statusCode;
  final String body;
  @override
  String toString() => 'The model rejected tool definitions ($statusCode)';
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/chat/model_reply_test.dart`
Expected: PASS (1 test).

- [ ] **Step 5: Commit**

```bash
git add lib/features/chat/application/model_reply.dart test/chat/model_reply_test.dart
git commit -m "feat: model reply types for tool calling"
```

---

### Task 9: Provider wire mapping

**Files:**
- Create: `lib/features/chat/data/tool_wire.dart`
- Test: `test/chat/tool_wire_test.dart`

**Interfaces:**
- Consumes: `ToolSchema` (Task 1), `ModelReply`/`ToolCall`/`ToolCallsModelReply`/`TextModelReply` (Task 8).
- Produces: `openAIToolSchema`, `claudeToolSchema`, `toOpenAIMessages`, `toClaudeMessages`, `claudeSystemPrompt`, `parseOpenAIReply`, `parseClaudeReply`, `isToolsUnsupported` - consumed by Task 10.

**Neutral message format used everywhere:**

```dart
{'role': 'system' | 'user' | 'assistant', 'content': String}
{'role': 'assistant_tool_calls', 'text': String?, 'raw': Object}
{'role': 'tool', 'call_id': String, 'name': String, 'content': String}
```

- [ ] **Step 1: Write the failing test**

`test/chat/tool_wire_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/application/model_reply.dart';
import 'package:lemontrackai/features/chat/data/tool_wire.dart';
import 'package:lemontrackai/features/chat/tools/assistant_tool.dart';

const _schema = ToolSchema(
  name: 'create_event',
  description: 'Create an event',
  parameters: {'type': 'object'},
);

const _openAIText = {
  'choices': [
    {'message': {'role': 'assistant', 'content': 'Hi there'}}
  ],
};

const _openAITools = {
  'choices': [
    {
      'message': {
        'role': 'assistant',
        'content': null,
        'tool_calls': [
          {
            'id': 'call_1',
            'type': 'function',
            'function': {'name': 'create_event', 'arguments': '{"title":"Study"}'},
          }
        ],
      }
    }
  ],
};

const _claudeTools = {
  'content': [
    {'type': 'text', 'text': 'On it'},
    {'type': 'tool_use', 'id': 'toolu_1', 'name': 'create_event', 'input': {'title': 'Study'}},
  ],
};

void main() {
  test('schemas are wrapped per provider', () {
    expect(openAIToolSchema(_schema), {
      'type': 'function',
      'function': {'name': 'create_event', 'description': 'Create an event', 'parameters': {'type': 'object'}},
    });
    expect(claudeToolSchema(_schema), {
      'name': 'create_event',
      'description': 'Create an event',
      'input_schema': {'type': 'object'},
    });
  });

  test('toOpenAIMessages replays tool calls and results', () {
    final neutral = [
      {'role': 'user', 'content': 'plan'},
      {'role': 'assistant_tool_calls', 'text': null, 'raw': [{'id': 'call_1'}]},
      {'role': 'tool', 'call_id': 'call_1', 'name': 'create_event', 'content': '{"ok":true}'},
    ];
    expect(toOpenAIMessages(neutral), [
      {'role': 'user', 'content': 'plan'},
      {'role': 'assistant', 'content': null, 'tool_calls': [{'id': 'call_1'}]},
      {'role': 'tool', 'tool_call_id': 'call_1', 'content': '{"ok":true}'},
    ]);
  });

  test('toClaudeMessages skips system, keeps raw blocks and batches tool results', () {
    final neutral = [
      {'role': 'system', 'content': 'sys'},
      {'role': 'user', 'content': 'plan'},
      {'role': 'assistant_tool_calls', 'text': null, 'raw': [{'type': 'tool_use', 'id': 'toolu_1'}]},
      {'role': 'tool', 'call_id': 'toolu_1', 'name': 'create_event', 'content': '{"ok":true}'},
    ];
    expect(claudeSystemPrompt(neutral), 'sys');
    expect(toClaudeMessages(neutral), [
      {'role': 'user', 'content': 'plan'},
      {'role': 'assistant', 'content': [{'type': 'tool_use', 'id': 'toolu_1'}]},
      {'role': 'user', 'content': [{'type': 'tool_result', 'tool_use_id': 'toolu_1', 'content': '{"ok":true}'}]},
    ]);
  });

  test('parseOpenAIReply returns text or tool calls', () {
    expect((parseOpenAIReply(_openAIText) as TextModelReply).text, 'Hi there');
    final tools = parseOpenAIReply(_openAITools) as ToolCallsModelReply;
    expect(tools.calls.single.name, 'create_event');
    expect(tools.calls.single.argumentsJson, '{"title":"Study"}');
    expect(tools.rawAssistantContent, isA<List>());
  });

  test('parseClaudeReply returns text or tool calls', () {
    const textReply = {
      'content': [
        {'type': 'text', 'text': 'Hi there'}
      ]
    };
    expect((parseClaudeReply(textReply) as TextModelReply).text, 'Hi there');
    final tools = parseClaudeReply(_claudeTools) as ToolCallsModelReply;
    expect(tools.calls.single.id, 'toolu_1');
    expect(tools.calls.single.argumentsJson, '{"title":"Study"}');
    expect(tools.text, 'On it');
  });

  test('isToolsUnsupported only matches tool-related client errors', () {
    expect(isToolsUnsupported(400, '{"error":"tools are not supported"}'), isTrue);
    expect(isToolsUnsupported(404, 'unknown field: functions'), isTrue);
    expect(isToolsUnsupported(401, 'invalid api key'), isFalse);
    expect(isToolsUnsupported(500, 'tools exploded'), isFalse);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/chat/tool_wire_test.dart`
Expected: FAIL - `tool_wire.dart` does not exist.

- [ ] **Step 3: Implement the mapping**

`lib/features/chat/data/tool_wire.dart`:

- `openAIToolSchema` / `claudeToolSchema` - as the test shows.
- `toOpenAIMessages` - map each neutral entry: user/assistant/system pass `role` + `content`; `assistant_tool_calls` becomes `{'role': 'assistant', 'content': text, 'tool_calls': raw}`; `tool` becomes `{'role': 'tool', 'tool_call_id': call_id, 'content': content}`.
- `toClaudeMessages` - skip `system`; user/assistant pass through; `assistant_tool_calls` becomes `{'role': 'assistant', 'content': raw}`; consecutive `tool` entries are merged into one `{'role': 'user', 'content': [{'type': 'tool_result', 'tool_use_id': ..., 'content': ...}]}`.
- `claudeSystemPrompt` - join all system contents with `\n`, return `null` when none.
- `parseOpenAIReply(Map<String, dynamic>)` - read `choices[0]['message']`; empty/missing `tool_calls` → `TextModelReply(content ?? '')`; else `ToolCallsModelReply(calls: ..., rawAssistantContent: toolCalls, text: content)`.
- `parseClaudeReply` - read `content` blocks; text blocks joined; `tool_use` blocks → `ToolCall(id: block['id'], name: block['name'], argumentsJson: jsonEncode(block['input']))`; none → `TextModelReply(text)` else `ToolCallsModelReply(calls: ..., rawAssistantContent: content, text: text.isEmpty ? null : text)`.
- `isToolsUnsupported(int statusCode, String body)` - true when `statusCode` is 400-499 and the lowercased body contains `tool` or `function`, and also contains one of `not supported`, `unsupported`, `does not support`, `unknown`.

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/chat/tool_wire_test.dart`
Expected: PASS (6 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/features/chat/data/tool_wire.dart test/chat/tool_wire_test.dart
git commit -m "feat: provider wire mapping for tool calling"
```

---

### Task 10: AIChatService tool requests

**Files:**
- Modify: `lib/features/chat/data/ai_chat_service.dart`
- Modify: `lib/providers/ai_engine_provider.dart` (add `activeModel`)
- Test: `test/chat/ai_chat_service_tools_test.dart`
- Test: `test/providers/ai_engine_config_test.dart`

**Interfaces:**
- Consumes: `ModelClient`, `ModelReply`, `ToolsUnsupportedException` (Task 8), wire functions (Task 9).
- Produces: `class AIChatService implements ModelClient`, `AIChatService(AiEngineConfig config, {Dio? dio})`, `AiEngineConfig.activeModel`.

- [ ] **Step 1: Write the failing tests**

`test/providers/ai_engine_config_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/providers/ai_engine_provider.dart';

void main() {
  test('activeModel follows the selected provider', () {
    expect(
      const AiEngineConfig(provider: AiProvider.ollama, ollamaModel: 'qwen2.5')
          .activeModel,
      'qwen2.5',
    );
    expect(
      const AiEngineConfig(provider: AiProvider.claude, claudeModel: 'claude-x')
          .activeModel,
      'claude-x',
    );
  });
}
```

`test/chat/ai_chat_service_tools_test.dart`:

```dart
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/application/model_reply.dart';
import 'package:lemontrackai/features/chat/data/ai_chat_service.dart';
import 'package:lemontrackai/features/chat/tools/assistant_tool.dart';
import 'package:lemontrackai/providers/ai_engine_provider.dart';

Dio _stubDio(Object response, {int statusCode = 200, void Function(RequestOptions)? onRequest}) {
  final dio = Dio();
  dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
    onRequest?.call(options);
    handler.resolve(Response(requestOptions: options, data: response, statusCode: statusCode));
  }));
  return dio;
}

const _tools = [
  ToolSchema(name: 'create_event', description: 'Create', parameters: {'type': 'object'}),
];

void main() {
  test('sendWithTools posts tool definitions and parses text', () async {
    late Map<String, dynamic> sent;
    late String path;
    final dio = _stubDio(
      {'choices': [{'message': {'role': 'assistant', 'content': 'Hi'}}]},
      onRequest: (o) {
        sent = o.data as Map<String, dynamic>;
        path = o.path;
      },
    );
    final service = AIChatService(
      const AiEngineConfig(provider: AiProvider.openAi, openAiKey: 'k', openAiModel: 'gpt-4o-mini'),
      dio: dio,
    );

    final reply = await service.sendWithTools(
      messages: [{'role': 'user', 'content': 'hi'}],
      tools: _tools,
    );

    expect((reply as TextModelReply).text, 'Hi');
    expect(path, contains('/chat/completions'));
    expect((sent['tools'] as List).single['function']['name'], 'create_event');
  });

  test('sendWithTools maps tool calls from the reply', () async {
    final dio = _stubDio({
      'choices': [
        {
          'message': {
            'role': 'assistant',
            'content': null,
            'tool_calls': [
              {'id': 'call_1', 'type': 'function', 'function': {'name': 'create_event', 'arguments': '{}'}}
            ],
          }
        }
      ],
    });
    final service = AIChatService(
      const AiEngineConfig(provider: AiProvider.openAi, openAiKey: 'k'),
      dio: dio,
    );

    final reply = await service.sendWithTools(messages: const [], tools: _tools);
    expect((reply as ToolCallsModelReply).calls.single.id, 'call_1');
  });

  test('sendWithTools converts a tools rejection into ToolsUnsupportedException', () async {
    final dio = Dio();
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      handler.reject(DioException(
        requestOptions: options,
        response: Response(
          requestOptions: options,
          statusCode: 400,
          data: {'error': 'tools are not supported'},
        ),
      ));
    }));
    final service = AIChatService(
      const AiEngineConfig(provider: AiProvider.openAi, openAiKey: 'k'),
      dio: dio,
    );

    await expectLater(
      service.sendWithTools(messages: const [], tools: _tools),
      throwsA(isA<ToolsUnsupportedException>()),
    );  });

  test('Claude requests carry the system prompt and tool schemas', () async {
    late Map<String, dynamic> sent;
    final dio = _stubDio(
      {'content': [{'type': 'text', 'text': 'Hi'}]},
      onRequest: (o) => sent = o.data as Map<String, dynamic>,
    );
    final service = AIChatService(
      const AiEngineConfig(provider: AiProvider.claude, claudeKey: 'k'),
      dio: dio,
    );

    final reply = await service.sendWithTools(
      messages: [
        {'role': 'system', 'content': 'sys'},
        {'role': 'user', 'content': 'hi'},
      ],
      tools: _tools,
    );

    expect((reply as TextModelReply).text, 'Hi');
    expect(sent['system'], 'sys');
    expect((sent['tools'] as List).single['input_schema'], {'type': 'object'});
  });
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test test/providers/ai_engine_config_test.dart test/chat/ai_chat_service_tools_test.dart`
Expected: FAIL - `activeModel` is not defined; `AIChatService` has no `sendWithTools`/`dio` parameter.

- [ ] **Step 3: Implement**

`lib/providers/ai_engine_provider.dart` - inside `AiEngineConfig`:

```dart
String get activeModel => switch (provider) {
      AiProvider.openAi => openAiModel,
      AiProvider.claude => claudeModel,
      AiProvider.openRouter => openRouterModel,
      AiProvider.custom => customModel,
      AiProvider.ollama => ollamaModel,
    };
```

`lib/features/chat/data/ai_chat_service.dart`:

- `class AIChatService implements ModelClient`; constructor `AIChatService(this.config, {Dio? dio}) : _dio = dio ?? Dio();`.
- `sendWithTools` switches on provider and calls `_postOpenAICompatible` for openAi/openRouter/custom/ollama, `_sendClaudeWithTools` for claude.
- `_postOpenAICompatible({required String url, required Map<String, dynamic> headers, required String model, required List<Map<String, dynamic>> messages, required List<ToolSchema> tools})`: post `{'model': model, 'messages': toOpenAIMessages(messages), 'tools': tools.map(openAIToolSchema).toList(), 'temperature': 0.7}`; on `DioException` check `isToolsUnsupported(e.response?.statusCode ?? 0, e.response?.data.toString() ?? '')` and throw `ToolsUnsupportedException`, else rethrow; parse with `parseOpenAIReply(response.data as Map<String, dynamic>)`.
- `_sendClaudeWithTools`: post `{'model': config.claudeModel, 'max_tokens': 1024, 'system': claudeSystemPrompt(messages), 'messages': toClaudeMessages(messages), 'tools': tools.map(claudeToolSchema).toList()}` to `https://api.anthropic.com/v1/messages` with the existing Claude headers; same DioException handling; parse with `parseClaudeReply`.
- Ollama reuses the OpenAI-compatible helper with `$baseUrl/v1/chat/completions` (the endpoint the current `_sendOllama` already uses).

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test test/providers/ai_engine_config_test.dart test/chat/ai_chat_service_tools_test.dart`
Expected: PASS (5 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/features/chat/data/ai_chat_service.dart lib/providers/ai_engine_provider.dart test/chat/ai_chat_service_tools_test.dart test/providers/ai_engine_config_test.dart
git commit -m "feat: native tool calling in AIChatService"
```

---

### Task 11: System prompt and loop core

**Files:**
- Create: `lib/features/chat/application/assistant_prompt.dart`
- Create: `lib/features/chat/application/assistant_loop.dart`
- Test: `test/chat/assistant_prompt_test.dart`
- Test: `test/chat/assistant_loop_test.dart`

**Interfaces:**
- Consumes: `ModelClient`, `ModelReply`, `TextModelReply`, `ToolCallsModelReply`, `ToolCall` (Task 8); `ToolRegistry` (Task 1); `ToolContext`; `toolContextProvider`, `toolRegistryProvider`, `toolsUnavailableProvider` (Task 7).
- Produces: `buildAssistantSystemPrompt(DateTime now)`, `AssistantOutcome`, `AssistantLoop({required Ref ref, required ModelClient client, required ToolRegistry registry})`, `AssistantLoop.run({required List<Map<String, String>> history})`.

- [ ] **Step 1: Write the failing prompt test**

`test/chat/assistant_prompt_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/application/assistant_prompt.dart';

void main() {
  test('the prompt carries the current time and the tool rules', () {
    final prompt = buildAssistantSystemPrompt(DateTime(2026, 12, 16, 9, 30));
    expect(prompt, contains('2026-12-16'));
    expect(prompt, contains('get_day_overview'));
    expect(prompt, contains('Never invent ids'));
  });
}
```

- [ ] **Step 2: Write the failing loop test**

`test/chat/assistant_loop_test.dart` - starts with the fakes from `test/tools/fake_repositories.dart` and a scripted client:

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/application/assistant_loop.dart';
import 'package:lemontrackai/features/chat/application/model_reply.dart';
import 'package:lemontrackai/features/chat/tools/assistant_tool.dart';
import 'package:lemontrackai/providers/assistant_providers.dart';
import 'package:lemontrackai/providers/repository_providers.dart';

import '../tools/fake_repositories.dart';

class FakeModelClient implements ModelClient {
  FakeModelClient(this._replies);
  final List<Object> _replies; // ModelReply entries, or Exceptions to throw
  final List<List<Map<String, dynamic>>> requests = [];

  @override
  Future<ModelReply> sendWithTools({
    required List<Map<String, dynamic>> messages,
    required List<ToolSchema> tools,
  }) async {
    requests.add(messages);
    final next = _replies.removeAt(0);
    if (next is Exception) throw next;
    return next as ModelReply;
  }
}

ProviderContainer _container(FakeModelClient client,
        {FakeScheduleRepository? schedule,
        FakeTimeBlockRepository? blocks,
        FakeKanbanRepository? kanban}) =>
    ProviderContainer(overrides: [
      modelClientProvider.overrideWithValue(client),
      scheduleRepositoryProvider.overrideWithValue(schedule ?? FakeScheduleRepository()),
      timeBlockRepositoryProvider.overrideWithValue(blocks ?? FakeTimeBlockRepository()),
      kanbanRepositoryProvider.overrideWithValue(kanban ?? FakeKanbanRepository()),
    ]);

void main() {
  test('a text-only reply passes through with no trace', () async {
    final container = _container(FakeModelClient([const TextModelReply('Hello')]));
    addTearDown(container.dispose);

    final outcome = await container.read(assistantLoopProvider).run(history: [
      {'role': 'user', 'content': 'hi'},
    ]);

    expect(outcome.text, 'Hello');
    expect(outcome.trace, isEmpty);
  });

  test('a tool call is executed before the final text', () async {
    final schedule = FakeScheduleRepository();
    final container = _container(
      FakeModelClient([
        ToolCallsModelReply(
          calls: [
            ToolCall(
              id: 'call_1',
              name: 'create_event',
              argumentsJson:
                  '{"title":"Study","start":"2026-12-16T10:00:00","end":"2026-12-16T11:00:00"}',
            )
          ],
          rawAssistantContent: const [],
        ),
        const TextModelReply('Done.'),
      ]),
      schedule: schedule,
    );
    addTearDown(container.dispose);

    final outcome = await container.read(assistantLoopProvider).run(history: [
      {'role': 'user', 'content': 'study tomorrow 10-11'},
    ]);

    expect(outcome.text, 'Done.');
    expect(outcome.trace.single, contains('Study'));
    expect(schedule.items.single.title, 'Study');
  });
}
```

(`modelClientProvider`, `assistantLoopProvider`, `toolsUnavailableProvider` are added to `lib/providers/assistant_providers.dart` in this task.)

- [ ] **Step 3: Run tests to verify they fail**

Run: `flutter test test/chat/assistant_prompt_test.dart test/chat/assistant_loop_test.dart`
Expected: FAIL - `assistant_prompt.dart` / `assistant_loop.dart` do not exist.

- [ ] **Step 4: Implement the prompt**

`lib/features/chat/application/assistant_prompt.dart`:

```dart
String buildAssistantSystemPrompt(DateTime now) => '''
You are LemonTrack's assistant, embedded in a personal planner app.
You can read and change the user's schedule events, time blocks and kanban cards through the provided tools.
Current date and time: ${now.toIso8601String()}.
Rules:
- Use tools whenever the user asks to see, create, change or link anything in the app. Never claim you did something without calling a tool.
- Never invent ids: look them up with get_day_overview or get_week_stats first.
- Keep replies short; the tool trace already shows what you did.
- If a request is ambiguous (for example no date), ask instead of guessing.''';
```

- [ ] **Step 5: Implement the loop core**

`lib/features/chat/application/assistant_loop.dart`:

```dart
class AssistantOutcome {
  const AssistantOutcome({required this.text, required this.trace});
  final String text;
  final List<String> trace;
}

class AssistantLoop {
  AssistantLoop({required this.ref, required this.client, required this.registry});
  final Ref ref;
  final ModelClient client;
  final ToolRegistry registry;

  static const int maxModelRoundTrips = 6;
  static const int maxToolExecutions = 10;

  Future<AssistantOutcome> run({required List<Map<String, String>> history}) async { ... }
}
```

`run` algorithm (this task implements the happy path only; Task 12 adds the limits):

1. `trace = <String>[]`, `working = [ {'role': 'system', 'content': buildAssistantSystemPrompt(DateTime.now())}, ...history ]`.
2. `reply = await client.sendWithTools(messages: working, tools: registry.schemas)`.
3. If `reply is TextModelReply` → return `AssistantOutcome(text: reply.text, trace: trace)`.
4. If `reply is ToolCallsModelReply`:
   - append `{'role': 'assistant_tool_calls', 'text': reply.text, 'raw': reply.rawAssistantContent}` to `working`;
   - for each `call` in order: find `registry.byName(call.name)`; decode `call.argumentsJson` (`'{}'` when empty) and require a `Map<String, dynamic>`; `result = await tool.execute(ref.read(toolContextProvider), args)`; append `{'role': 'tool', 'call_id': call.id, 'name': call.name, 'content': jsonEncode(result.toJson())}` to `working`; add `result.summary` to `trace`;
   - go back to step 2.

Add to `lib/providers/assistant_providers.dart`:

```dart
final modelClientProvider = Provider<ModelClient>(
    (ref) => AIChatService(ref.watch(aiEngineProvider)));

final toolsUnavailableProvider = StateProvider<Set<String>>((ref) => <String>{});

final assistantLoopProvider = Provider<AssistantLoop>((ref) => AssistantLoop(
      ref: ref,
      client: ref.watch(modelClientProvider),
      registry: ref.watch(toolRegistryProvider),
    ));
```

- [ ] **Step 6: Run tests to verify they pass**

Run: `flutter test test/chat/assistant_prompt_test.dart test/chat/assistant_loop_test.dart`
Expected: PASS (3 tests).

- [ ] **Step 7: Commit**

```bash
git add lib/features/chat/application/assistant_prompt.dart lib/features/chat/application/assistant_loop.dart lib/providers/assistant_providers.dart test/chat/assistant_prompt_test.dart test/chat/assistant_loop_test.dart
git commit -m "feat: assistant loop core"
```

---

### Task 12: Loop limits and failure handling

**Files:**
- Modify: `lib/features/chat/application/assistant_loop.dart`
- Test: `test/chat/assistant_loop_test.dart` (append tests)

**Interfaces:**
- Consumes: everything from Task 11; `ToolsUnsupportedException` (Task 8); `AiEngineConfig.activeModel` (Task 10).
- Produces: `AssistantLoop` now honors `maxModelRoundTrips`, `maxToolExecutions`, the no-tools fallback, and never throws for model/tool failures.

- [ ] **Step 1: Write the failing tests**

Append to `test/chat/assistant_loop_test.dart`:

```dart
  test('malformed arguments become a failed trace line and the loop continues', () async {
    final container = _container(FakeModelClient([
      ToolCallsModelReply(
        calls: [const ToolCall(id: 'c1', name: 'create_event', argumentsJson: '{not json')],
        rawAssistantContent: const [],
      ),
      const TextModelReply('Sorry, that failed.'),
    ]));
    addTearDown(container.dispose);

    final outcome = await container.read(assistantLoopProvider).run(history: [
      {'role': 'user', 'content': 'go'},
    ]);

    expect(outcome.text, 'Sorry, that failed.');
    expect(outcome.trace.single, contains('Failed'));
  });

  test('an unknown tool name is reported back to the model', () async {
    final client = FakeModelClient([
      ToolCallsModelReply(
        calls: [const ToolCall(id: 'c1', name: 'rm_rf', argumentsJson: '{}')],
        rawAssistantContent: const [],
      ),
      const TextModelReply('ok'),
    ]);
    final container = _container(client);
    addTearDown(container.dispose);

    await container.read(assistantLoopProvider).run(history: [
      {'role': 'user', 'content': 'go'},
    ]);

    final toolResult = client.requests.last.last as Map<String, dynamic>;
    expect(toolResult['role'], 'tool');
    expect(toolResult['content'], contains('unknown tool'));
  });

  test('stops executing after the cap but answers every call', () async {
    final calls = List.generate(
        12,
        (i) => ToolCall(id: 'c$i', name: 'get_day_overview', argumentsJson: '{}'));
    final client = FakeModelClient([
      ToolCallsModelReply(calls: calls, rawAssistantContent: const []),
      const TextModelReply('done'),
    ]);
    final container = _container(client);
    addTearDown(container.dispose);

    final outcome = await container.read(assistantLoopProvider).run(history: [
      {'role': 'user', 'content': 'go'},
    ]);

    expect(outcome.trace, hasLength(10));
    expect((client.requests.last as List).where((m) => m['role'] == 'tool'),
        hasLength(12));
  });

  test('stops after the round-trip cap', () async {
    final loopReplies = List.generate(
      6,
      (_) => ToolCallsModelReply(
        calls: [const ToolCall(id: 'c', name: 'get_day_overview', argumentsJson: '{}')],
        rawAssistantContent: const [],
      ));
    final container = _container(FakeModelClient(loopReplies));
    addTearDown(container.dispose);

    final outcome = await container.read(assistantLoopProvider).run(history: [
      {'role': 'user', 'content': 'go'},
    ]);

    expect(outcome.text, contains('Stopped after 6 steps'));
  });

  test('a provider error becomes an outcome, not an exception', () async {
    final container = _container(FakeModelClient([Exception('network down')]));
    addTearDown(container.dispose);

    final outcome = await container.read(assistantLoopProvider).run(history: [
      {'role': 'user', 'content': 'go'},
    ]);

    expect(outcome.text, contains('network down'));
  });

  test('a tools rejection falls back to plain chat and is remembered', () async {
    final client = FakeModelClient([
      ToolsUnsupportedException(400, 'tools are not supported'),
      const TextModelReply('plain answer'),
    ]);
    final container = _container(client);
    addTearDown(container.dispose);

    final outcome = await container.read(assistantLoopProvider).run(history: [
      {'role': 'user', 'content': 'hi'},
    ]);

    expect(outcome.text, 'plain answer');
    expect(container.read(toolsUnavailableProvider), isNotEmpty);
  });
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test test/chat/assistant_loop_test.dart`
Expected: FAIL - no caps, no fallback, exceptions escape.

- [ ] **Step 3: Implement the limits**

In `run`:

- Wrap the whole body in `try { ... } catch (e) { return AssistantOutcome(text: 'Stopped after $rounds steps: $e', trace: trace); }`.
- Track `rounds` (increment before each `sendWithTools`) and `executed`.
- Before sending: `final engineKey = '${ref.read(aiEngineProvider).provider.name}/${ref.read(aiEngineProvider).activeModel}';` and start with `var tools = ref.read(toolsUnavailableProvider).contains(engineKey) ? const <ToolSchema>[] : registry.schemas;`
- `_send` helper: on `ToolsUnsupportedException`, if `trace.isNotEmpty` rethrow; otherwise `ref.read(toolsUnavailableProvider.notifier).update((s) => {...s, engineKey}); tools = const [];` and retry once with the same messages.
- In the tool batch: when `executed >= maxToolExecutions`, do not execute; append a tool result with `jsonEncode({'ok': false, 'error': 'step limit reached'})`; otherwise `executed++` before executing.
- `tool == null` → tool result `jsonEncode({'ok': false, 'error': 'unknown tool ${call.name}'})` and trace `'Failed: unknown tool ${call.name}'`.
- Argument decode or execution errors are caught per call: `ToolResult.failure('Tool ${call.name} failed: $e')`.
- After a successful mutating tool: `ref.invalidate(timeBlockControllerProvider); ref.invalidate(kanbanControllerProvider); ref.invalidate(scheduleControllerProvider);`
- After the loop: `return AssistantOutcome(text: 'Stopped after $maxModelRoundTrips steps.', trace: trace);`

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test test/chat/assistant_loop_test.dart`
Expected: PASS (8 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/features/chat/application/assistant_loop.dart test/chat/assistant_loop_test.dart
git commit -m "feat: loop limits and provider fallback"
```

---

### Task 13: Message trace and repository delegation

**Files:**
- Modify: `lib/features/chat/domain/message.dart`
- Modify: `lib/features/chat/data/local/chat_repository_local.dart`
- Modify: `lib/providers/repository_providers.dart`
- Test: `test/chat/chat_repository_trace_test.dart`

**Interfaces:**
- Consumes: `assistantLoopProvider`, `modelClientProvider` (Tasks 11-12).
- Produces: `Message.trace` (`List<String>`, default `const []`); `LocalChatRepository({required Ref ref})`; every chat send now runs through the loop.

- [ ] **Step 1: Write the failing test**

`test/chat/chat_repository_trace_test.dart`:

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/application/model_reply.dart';
import 'package:lemontrackai/features/chat/data/chat_repository.dart';
import 'package:lemontrackai/features/chat/tools/assistant_tool.dart';
import 'package:lemontrackai/providers/assistant_providers.dart';
import 'package:lemontrackai/providers/repository_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../tools/fake_repositories.dart';

class _ScriptedClient implements ModelClient {
  _ScriptedClient(this.replies);
  final List<ModelReply> replies;
  int calls = 0;

  @override
  Future<ModelReply> sendWithTools({
    required List<Map<String, dynamic>> messages,
    required List<ToolSchema> tools,
  }) async {
    calls++;
    return replies.removeAt(0);
  }
}

void main() {
  testWidgets('sendMessage persists the loop trace on the assistant message',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final schedule = FakeScheduleRepository();
    final container = ProviderContainer(overrides: [
      modelClientProvider.overrideWithValue(_ScriptedClient([
        ToolCallsModelReply(
          calls: [
            ToolCall(
              id: 'c1',
              name: 'create_event',
              argumentsJson:
                  '{"title":"Study","start":"2026-12-16T10:00:00","end":"2026-12-16T11:00:00"}',
            )
          ],
          rawAssistantContent: const [],
        ),
        const TextModelReply('Scheduled.'),
      ])),
      scheduleRepositoryProvider.overrideWithValue(schedule),
      timeBlockRepositoryProvider.overrideWithValue(FakeTimeBlockRepository()),
      kanbanRepositoryProvider.overrideWithValue(FakeKanbanRepository()),
    ]);
    addTearDown(container.dispose);

    final repo = container.read(chatRepositoryProvider);
    final thread = await repo.createThread();
    final reply = await repo.sendMessage(thread.id, 'study tomorrow 10-11');

    expect(reply.content, 'Scheduled.');
    expect(reply.trace.single, contains('Study'));
    expect(schedule.items.single.title, 'Study');

    final stored = await repo.getMessages(thread.id);
    expect(stored.last.trace, reply.trace);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/chat/chat_repository_trace_test.dart`
Expected: FAIL - `Message` has no `trace`; the repository calls the model directly.

- [ ] **Step 3: Implement**

- `message.dart`: add `final List<String> trace;`, constructor `this.trace = const []`, and `List<String>? trace` in `copyWith`.
- `chat_repository_local.dart`:
  - constructor `LocalChatRepository({required this.ref})`, drop `aiConfig`.
  - `_loadMessages`: `trace: (m['trace'] as List?)?.cast<String>() ?? const []`.
  - `_saveMessages`: include `'trace': m.trace`.
  - `sendMessage`: replace the `AIChatService` block with:
    ```dart
    final history = messages
        .map((m) => {
              'role': m.role == MessageRole.user ? 'user' : 'assistant',
              'content': m.content,
            })
        .toList();
    final outcome = await ref.read(assistantLoopProvider).run(history: history);
    replyText = outcome.text;
    replyTrace = outcome.trace;
    ```
    (keep the existing `try/catch` around it), and give the reply `Message` `trace: replyTrace`.
- `repository_providers.dart`: `return LocalChatRepository(ref: ref);` in both branches (and drop the now-unused `aiConfig` local).

Entry-point mapping (spec resolution 3): because the delegation lives in `LocalChatRepository.sendMessage`, `ChatScreen._send`, the home pill `_send` and `ChatActions.createNewChat(initialMessage:)` all go through the loop without touching their call sites, and the repository interface keeps its existing methods.

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/chat/chat_repository_trace_test.dart`
Expected: PASS (1 test).

- [ ] **Step 5: Commit**

```bash
git add lib/features/chat/domain/message.dart lib/features/chat/data/local/chat_repository_local.dart lib/providers/repository_providers.dart test/chat/chat_repository_trace_test.dart
git commit -m "feat: persist assistant tool traces"
```

---

### Task 14: Render the trace in the message bubble

**Files:**
- Modify: `lib/features/chat/presentation/widgets/message_bubble.dart`
- Test: `test/chat/message_bubble_test.dart`

**Interfaces:**
- Consumes: `Message.trace` (Task 13), `GeminiTheme` (`lib/core/theme/astryx_theme.dart`).

- [ ] **Step 1: Write the failing test**

`test/chat/message_bubble_test.dart`:

```dart
import 'package:astryx_ui/astryx_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/core/theme/astryx_theme.dart';
import 'package:lemontrackai/features/chat/domain/message.dart';
import 'package:lemontrackai/features/chat/presentation/widgets/message_bubble.dart';

void main() {
  testWidgets('assistant bubbles list their tool trace', (tester) async {
    await tester.pumpWidget(AstryxThemeProvider(
      theme: GeminiTheme.theme,
      mode: AstryxColorMode.dark,
      child: MaterialApp(
        home: Scaffold(
          body: MessageBubble(
            message: Message(
              id: 'm1',
              threadId: 't1',
              role: MessageRole.assistant,
              content: 'Done.',
              timestamp: DateTime(2026, 12, 16),
              trace: const ['Created event \'Study\''],
            ),
          ),
        ),
      ),
    ));

    expect(find.text('Done.'), findsOneWidget);
    expect(find.text('Created event \'Study\''), findsOneWidget);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/chat/message_bubble_test.dart`
Expected: FAIL - the trace is not rendered.

- [ ] **Step 3: Implement**

In the assistant branch of `MessageBubble`, wrap the existing `SelectableText` in a `Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [...])` and, when `message.trace.isNotEmpty`, append:

```dart
const SizedBox(height: 6),
for (final line in message.trace)
  Padding(
    padding: const EdgeInsets.only(top: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.build_circle_outlined, size: 12,
            color: astryx.color(AstryxColorToken.textSecondary)),
        const SizedBox(width: 6),
        Expanded(
          child: Text(line,
              style: astryx.textStyle(AstryxTypeRole.body).copyWith(
                    fontSize: 12,
                    color: astryx.color(AstryxColorToken.textSecondary),
                  )),
        ),
      ],
    ),
  ),
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/chat/message_bubble_test.dart`
Expected: PASS (1 test).

- [ ] **Step 5: Commit**

```bash
git add lib/features/chat/presentation/widgets/message_bubble.dart test/chat/message_bubble_test.dart
git commit -m "feat: show tool traces under assistant replies"
```

---

### Task 15: Full verification

**Files:** none.

- [ ] **Step 1: Run the whole test suite**

Run: `flutter test`
Expected: all tests pass, including the existing smoke tests.

- [ ] **Step 2: Run the analyzer**

Run: `flutter analyze`
Expected: no errors or warnings (pre-existing `material.dart` deprecation infos are acceptable).

- [ ] **Step 3: Manual check against a real provider**

Run the app, configure a tool-capable model (e.g. `gpt-4o-mini` on OpenAI or `qwen2.5` via Ollama), and send: "Block 2 hours for deep work tomorrow at 10 and add a card for it."
Expected: the reply confirms, a time block and kanban card exist, and the trace is listed under the reply.

- [ ] **Step 4: Final commit if anything changed**

```bash
git add -A
git commit -m "chore: assistant tool layer verification fixes"
```
