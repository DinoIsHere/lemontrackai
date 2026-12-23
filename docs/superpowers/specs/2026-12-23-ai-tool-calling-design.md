# AI Tool Calling Layer — Design (Approach B)

Date: 2026-12-23
Status: Awaiting approval

## Intent and why

Today the AI in LemonTrack can only talk. The user wants the AI to be able to
do **everything a user can** in the app: manage assignments, schedule events,
kanban cards, and time blocks, and answer questions about them. Chosen
approach: **B — a single `apply_action` tool**, with **user confirmation on
destructive actions**.

## Goals

- AI can create, update, delete, and query: assignments, schedule events,
  kanban cards, time blocks.
- AI can chain actions (e.g. "add the biology exam and block study time for
  it") via a result-feedback loop.
- Destructive actions (any `delete_*`) require an explicit Confirm/Cancel tap
  in the chat before executing.
- Works with all OpenAI-compatible cloud providers (OpenAI, Gemini, Groq,
  Mistral, DeepSeek, xAI, Together, OpenRouter, Custom) — one code path.
- Works (best-effort) with the local GGUF engine via a prompt-based JSON
  protocol, clearly marked as weaker.

## Non-goals / anti-goals

- No per-tool JSON schemas (that was approach A). One schema, one router.
- No settings changes by AI (name, provider keys, theme) in v1 — an AI
  editing its own API key is a footgun. Can be added later.
- No AI-driven navigation of the UI in v1.
- No native Claude tool-format support in v1 (Claude path degrades to the
  prompt-based protocol, same as local).

## Constraints

- History passed to providers is `List<Map<String, String>>`; the action loop
  must inject tool results without breaking the existing history shape.
- Repositories are async and return domain objects; after mutations the chat
  layer must invalidate the relevant Riverpod `FutureProvider`s so open
  screens refresh.
- Dates arrive as natural language ("next Tuesday"); the model must emit ISO
  8601, resolved against a "today is <date>" line in the system prompt.

## Approach chosen (and why not the others)

- **B (chosen):** single `apply_action` tool. Smallest schema surface, works
  acceptably with weak local models, half-day-scale build.
- **A (rejected for now):** ~25 typed tools; most reliable with strong cloud
  models but far more code, and B's router can migrate to A later.
- **C (folded into B):** read + write ship together since B makes writes as
  cheap as reads.

## Design

### 1. Action protocol

One tool named `apply_action`:

```json
{ "action": "<action_name>", "args": { ... } }
```

Action set (v1):

| Domain | Actions |
|---|---|
| Assignments | `create_assignment`, `update_assignment`, `delete_assignment`, `list_assignments` (filters: subject, due range, status) |
| Schedule | `create_event`, `update_event`, `delete_event`, `list_events` (date range) |
| Kanban | `create_card`, `update_card`, `move_card`, `delete_card`, `list_cards` |
| Time blocks | `create_block`, `update_block`, `delete_block`, `list_blocks` (date range) |

`update_*` actions take an `id` plus only the fields to change. `list_*`
results are returned to the model as compact JSON it can summarize.

### 2. Where it lives

New `lib/features/chat/data/ai_actions/`:

- `action_types.dart` — sealed action/result types, JSON parse + validate.
- `action_handlers.dart` — routes each action to the right repository via
  Riverpod `ref`, invalidates providers after mutations. Handlers return
  human-readable + JSON results.
- `tool_loop.dart` — the send loop (below).

### 3. The loop (cloud providers)

1. `sendMessage` gains an optional tool-enabled path: system prompt
   (persona, today's date, action catalog with arg schemas and rules) +
   `tools: [apply_action]` on the OpenAI-compatible request.
2. If the response contains a `tool_calls` entry for `apply_action`:
   parse → validate → **confirmation gate** → execute → append result to
   the conversation as a tool message → re-request (max 5 iterations).
3. Final text response is displayed normally.

### 4. Confirmation gate (destructive actions)

- When the parsed action is `delete_*`, the chat controller stores a
  *pending action* and renders a bubble with the action summary
  ("Delete assignment 'Biology lab report' due Fri?") and Confirm / Cancel
  buttons.
- Confirm → handler executes, loop resumes with "user confirmed" result.
- Cancel → loop resumes with "user declined; do not retry" result.
- Only one pending action at a time; a new user message cancels it.

### 5. Local / non-tool-capable engines

Local GGUF and Claude: no `tools` param. The system prompt instead instructs
the model to reply with a fenced `apply_action` JSON block; the loop detects
and parses it from plain text. Malformed JSON → one repair retry, then the
AI is told to answer without acting. Clearly a degraded mode.

## What's left to the builder

- Exact system-prompt wording and the arg schema table in the prompt.
- Provider-invalidation granularity (invalidate all list providers vs
  per-domain).
- Widget/bubble design for the confirmation UI (follows existing chat
  widgets).
- Test strategy: unit tests for parse/validate/handlers; the loop is
  exercised with a fake Dio.
