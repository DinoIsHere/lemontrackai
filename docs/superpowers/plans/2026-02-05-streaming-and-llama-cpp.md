# Streaming + llama.cpp Provider Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Stream AI chat replies token-by-token in the UI and add llama.cpp (`llama-server`) as a first-class provider with model listing and a health check.

**Architecture:** Add `sendMessageStream` alongside the existing non-streaming path: `AIChatService` exposes per-provider SSE/NDJSON delta streams, `LocalChatRepository.sendMessageStreaming` persists the user message, re-yields deltas, and persists the final assistant message on completion, and `ChatScreen` renders the growing bubble. llama.cpp rides the shared OpenAI-style SSE parser plus dedicated config, listing, and health-check support.

**Tech Stack:** Flutter/Dart, Riverpod, Dio (ResponseType.stream for SSE), SharedPreferences.

**Spec:** `docs/superpowers/specs/2026-02-05-streaming-and-llama-cpp-design.md`

## Global Constraints

- No on-device inference; llama.cpp is reached over HTTP via `llama-server`.
- `IsarChatRepository` is untouched; all streaming work targets `LocalChatRepository` (the wired path).
- One SSE parser per wire format: OpenAI-style (shared by OpenAI/OpenRouter/Custom/llama.cpp), Claude events, Ollama NDJSON.
- Providers that fail to stream fall back to the existing non-streaming `sendMessage`; chat must never break because a server lacks SSE.
- Persisted messages contain only final assistant text; streaming placeholders are in-memory only (`Message.isStreaming`, never written to storage).
- Existing non-streaming `sendMessage` behavior is preserved unchanged.

## Review Focus

- **SSE chunks split across TCP packets** — a `data:` line may arrive in pieces; the parser must buffer until a complete line, not crash or drop text. Pinned by test in Task 1.
- **`[DONE]` sentinel and whitespace-only chunks** — OpenAI-style streams end with `data: [DONE]`; Claude's stream ends with `message_stop`. Neither may be appended to message text. Pinned by tests in Task 1.
- **Provider stream failure** — if the request fails before any delta, the user must still get a reply via non-streaming fallback; mid-stream errors surface as a bubble error, not a crash. Pinned by tests in Tasks 2 and 3.
- **llama.cpp server down** — model listing and health check must return empty/false gracefully (no unhandled exception), matching existing `_fetchCustomModels` behavior. Pinned by test in Task 4.
- **Streaming state must not leak into persistence** — the `isStreaming` placeholder is never written to storage; persisted assistant content equals the fully assembled stream text. Pinned by test in Task 5.

---

### Task 1: SSE / NDJSON stream parsers

**Files:**
- Create: `lib/features/chat/data/stream_parsers.dart`
- Test: `test/features/chat/data/stream_parsers_test.dart`

**Interfaces:**
- Consumes: nothing (pure Dart).
- Produces:
  - `Stream<String> parseOpenAiSseStream(Stream<Uint8List> byteStream)` — parses OpenAI-style SSE (`data: {...}` lines, `chat.completion.chunk`, delta at `choices[0].delta.content`), skipping `[DONE]`.
  - `Stream<String> parseClaudeSseStream(Stream<Uint8List> byteStream)` — parses Claude SSE events, yielding `text` from `content_block_delta` deltas.
  - `Stream<String> parseOllamaNdjsonStream(Stream<Uint8List> byteStream)` — parses newline-delimited JSON, yielding `message.content`, stopping at `done: true`.
  - All three take a raw byte stream and internally decode UTF-8, buffering partial lines.

- [ ] **Step 1: Write failing tests** — `test/features/chat/data/stream_parsers_test.dart` with a helper that converts a `List<String>` of chunks into `Stream<Uint8List>`, and tests:
  - `parseOpenAiSseStream` yields concatenated delta contents from well-formed chunks (`data: {"choices":[{"delta":{"content":"Hel"}}]}\n\n` etc.) and terminates on `data: [DONE]`.
  - a chunk containing a split `data:` line (split mid-JSON across two byte chunks) still parses correctly.
  - `parseClaudeSseStream` yields text from `event: content_block_delta` / `data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"Hi"}}` lines and ignores `message_stop`.
  - `parseOllamaNdjsonStream` yields `message.content` per line and stops at `{"done":true}`; a JSON line split across two byte chunks still parses.

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test test/features/chat/data/stream_parsers_test.dart`
Expected: FAIL — `stream_parsers.dart` doesn't exist.

- [ ] **Step 3: Implement the three parsers in `lib/features/chat/data/stream_parsers.dart`**

Shared internal line-buffering: accumulate decoded UTF-8 text, split on `\n`, keep the trailing partial line in the buffer. Each `data:` payload is `jsonDecode`d; unknown shapes are skipped, not thrown.

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test test/features/chat/data/stream_parsers_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add lib/features/chat/data/stream_parsers.dart test/features/chat/data/stream_parsers_test.dart
git commit -m "feat: add SSE/NDJSON delta stream parsers"
```

### Task 2: `AIChatService.sendMessageStream` + fallback, non-Claude/Ollama providers

**Files:**
- Modify: `lib/features/chat/data/ai_chat_service.dart`
- Test: `test/features/chat/data/ai_chat_service_stream_test.dart`

**Interfaces:**
- Consumes: parsers from Task 1.
- Produces: `Stream<String> sendMessageStream(String message, {List<Map<String, String>> history})` on `AIChatService` — for `openAi`, `openRouter`, `custom`, `llamaCpp` (Task 3 adds the enum value; this task uses the OpenAI-style path for those four cases, with llama.cpp handled under the same branch), `claude`, `ollama`. Also produces `Future<bool> pingLlamaCpp()` and `Future<List<String>> fetchLlamaCppModels()` used by Task 6.

- [ ] **Step 1: Write failing tests** — `test/features/chat/data/ai_chat_service_stream_test.dart`: spin a local `HttpServer` (`HttpServer.bind(InternetAddress.loopbackIPv4, 0)`) that emits an OpenAI-style SSE body; build `AiEngineConfig(provider: AiProvider.custom, customBaseUrl: serverUrl)`; assert `sendMessageStream` yields the deltas and that history + user message were sent as `messages` with `stream: true`. Also test `pingLlamaCpp` true/false and `fetchLlamaCppModels` against a stub server.

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test test/features/chat/data/ai_chat_service_stream_test.dart`
Expected: FAIL — method doesn't exist.

- [ ] **Step 3: Implement in `ai_chat_service.dart`**

Each provider branch posts with `options: Options(responseType: ResponseType.stream, headers: ...)` and the same request body as its non-streaming counterpart (plus `stream: true` for OpenAI-style providers), pipes `response.data.stream` through the Task 1 parser, and yields the deltas. Add `pingLlamaCpp()` (GET `{base}/health`, returns `response.statusCode == 200`, false on any error) and `fetchLlamaCppModels()` (GET `{base}/v1/models`, same shape as `_fetchCustomModels`, returns `[]` on error). Claude and Ollama stream branches may throw `UnimplementedError` in this task; Task 3 fills them.

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test test/features/chat/data/ai_chat_service_stream_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add lib/features/chat/data/ai_chat_service.dart test/features/chat/data/ai_chat_service_stream_test.dart
git commit -m "feat: add streaming to AIChatService for OpenAI-style providers + llama.cpp helpers"
```

### Task 3: Claude + Ollama streaming, llama.cpp config, streaming fallback wiring

**Files:**
- Modify: `lib/features/chat/data/ai_chat_service.dart`
- Modify: `lib/providers/ai_engine_provider.dart`
- Test: `test/features/chat/data/ai_chat_service_stream_fallback_test.dart`

**Interfaces:**
- Consumes: Task 1 parsers, Task 2 stream plumbing.
- Produces: `AiProvider.llamaCpp` enum value; `AiEngineConfig.llamaCppBaseUrl` (default `'http://localhost:8080'`), `.llamaCppApiKey` (default `''`), `.llamaCppModel` (default `''`), each with `copyWith` support, persisted under keys `ai_llamacpp_url` / `ai_llamacpp_key` / `ai_llamacpp_model` and enum string `'llamacpp'`; setters `setLlamaCppBaseUrl`, `setLlamaCppApiKey`, `setLlamaCppModel` on `AiEngineNotifier`. `sendMessageStream` covers all six providers.

- [ ] **Step 1: Write failing tests** — `test/features/chat/data/ai_chat_service_stream_fallback_test.dart`: stub HTTP servers emitting a Claude SSE stream and an Ollama NDJSON stream; assert the corresponding configs stream correctly. Config tests: `AiProvider.llamaCpp` round-trips through `AiEngineNotifier` persistence (can be covered by a plain `AiEngineConfig` default-value test plus enum-string test on the notifier's mapping — keep it simple: assert defaults and `copyWith`).

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test test/features/chat/data/ai_chat_service_stream_fallback_test.dart`
Expected: FAIL.

- [ ] **Step 3: Implement**

Fill the Claude (`parseClaudeSseStream`) and Ollama (`parseOllamaNdjsonStream` → `/api/chat`) stream branches in `ai_chat_service.dart`. Add the `llamaCpp` enum value, config fields, defaults, persistence keys, and setters in `ai_engine_provider.dart`.

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test test/features/chat/data/ai_chat_service_stream_fallback_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add lib/features/chat/data/ai_chat_service.dart lib/providers/ai_engine_provider.dart test/features/chat/data/ai_chat_service_stream_fallback_test.dart
git commit -m "feat: Claude/Ollama streaming + llama.cpp provider config"
```

### Task 4: llama.cpp in the settings UI

**Files:**
- Modify: `lib/features/settings/presentation/ai_engine_screen.dart`
- Test: `test/features/settings/presentation/ai_engine_screen_test.dart`

**Interfaces:**
- Consumes: `AiProvider.llamaCpp`, config fields and setters from Task 3; `pingLlamaCpp`, `fetchLlamaCppModels` from Task 2.
- Produces: working settings panel for llama.cpp.

- [ ] **Step 1: Write failing widget test** — `test/features/settings/presentation/ai_engine_screen_test.dart`: pump `AiEngineScreen` inside a `ProviderScope` with SharedPreferences mocked (`SharedPreferences.setMockInitialValues({})`), select "llama.cpp (Local)" in the provider dropdown, assert the Base URL field appears prefilled with `http://localhost:8080` and the health-check row shows a "Check" affordance.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/features/settings/presentation/ai_engine_screen_test.dart`
Expected: FAIL — no llama.cpp option.

- [ ] **Step 3: Implement in `ai_engine_screen.dart`**

Add the dropdown item; panel with Base URL, API key (optional, obscured), model dropdown fed by `fetchLlamaCppModels` (same refresh pattern as other providers), and a health-check row: status dot (gray = unchecked, green = up, red = down) + "Check" button calling `pingLlamaCpp`. Fix in passing: give Claude's model field a proper `TextEditingController` created in `initState` (like `_customBaseUrl`) instead of a new one per build.

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/features/settings/presentation/ai_engine_screen_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add lib/features/settings/presentation/ai_engine_screen.dart test/features/settings/presentation/ai_engine_screen_test.dart
git commit -m "feat: first-class llama.cpp provider in AI Engine settings"
```

### Task 5: Repository streaming + chat UI rendering

**Files:**
- Modify: `lib/features/chat/data/chat_repository.dart`
- Modify: `lib/features/chat/data/local/chat_repository_local.dart`
- Modify: `lib/features/chat/presentation/chat_screen.dart`
- Modify: `lib/features/chat/presentation/widgets/message_bubble.dart` (only if it needs an `isStreaming` affordance — read it first; `Message` already has the flag)
- Test: `test/features/chat/data/local_chat_repository_streaming_test.dart`

**Interfaces:**
- Consumes: `AIChatService.sendMessageStream` (Task 2/3).
- Produces: `Stream<String> sendMessageStreaming(String threadId, String content)` on `ChatRepository` and `LocalChatRepository`. On completion the assistant message is persisted (single write) with the assembled text; on stream error nothing assistant-side is persisted.

- [ ] **Step 1: Write failing tests** — `test/features/chat/data/local_chat_repository_streaming_test.dart`: stub HTTP server emitting a multi-delta SSE stream; build a `LocalChatRepository` against a mocked prefs-backed config (`ProviderScope` override or direct construction with an `AiEngineConfig(provider: AiProvider.custom, customBaseUrl: ...)`); collect the stream; assert (a) the yielded concatenation equals the full text, (b) `getMessages(threadId)` afterwards contains the user message and one assistant message whose content equals the assembled text and whose `isStreaming` is false, (c) thread title/updatedAt updated as in `sendMessage`.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/features/chat/data/local_chat_repository_streaming_test.dart`
Expected: FAIL — method doesn't exist.

- [ ] **Step 3: Implement**

`ChatRepository` gains the abstract method; `LocalChatRepository.sendMessageStreaming` mirrors `sendMessage`'s persistence flow but yields deltas from `service.sendMessageStream` (rethrow errors after user-message persistence — the UI owns fallback messaging), then persists the assembled assistant reply on normal completion. `ChatScreen._send`: when the repository exposes streaming, insert an in-memory streaming `Message` (`isStreaming: true`, appended below persisted messages, not via `messagesProvider`), show `TypingIndicator` until the first delta, append deltas to the bubble, and on completion invalidate `messagesProvider`/`threadsProvider` so the persisted messages replace the placeholder; on error, replace the placeholder content with the error text and keep the non-streaming fallback as today's behavior when the stream throws before any delta.

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test test/features/chat/data/local_chat_repository_streaming_test.dart`
Expected: PASS

- [ ] **Step 5: Run the full suite + analyzer**

Run: `flutter test && flutter analyze`
Expected: all PASS, no new analyzer issues.

- [ ] **Step 6: Commit**

```bash
git add lib/features/chat/data/chat_repository.dart lib/features/chat/data/local/chat_repository_local.dart lib/features/chat/presentation/chat_screen.dart lib/features/chat/presentation/widgets/message_bubble.dart test/features/chat/data/local_chat_repository_streaming_test.dart
git commit -m "feat: stream AI replies into chat UI with persistence on completion"
```

### Task 6: Manual verification against a real llama-server (no code)

**Files:** none.

**Interfaces:**
- Consumes: everything above.

- [ ] **Step 1: If a local llama-server is available, smoke-test**

Run `llama-server` with any small GGUF model, point the app's llama.cpp provider at it, verify model listing, health dot, and a streamed reply in chat. If no server is available, skip and note it in the handoff summary.

- [ ] **Step 2: Hand off**

Report which tasks passed, the skipped manual step, and the branch state.
