# Streaming + First-Class llama.cpp Provider — Design

Date: 2026-02-05

## Intent & why

Chat currently blocks until the full AI reply arrives, which feels slow, and
llama.cpp (`llama-server`) is only reachable through the generic
"Custom (OpenAI-compatible)" option with no dedicated identity. We want:

1. **Streaming responses** — tokens render in the chat bubble as they arrive.
2. **A first-class llama.cpp provider** — named option, sensible defaults, model
   listing, and a server health check.

## Goals

- Streamed replies for every provider that supports SSE streaming (OpenAI,
  Claude, OpenRouter, Custom, llama.cpp) and Ollama via its native NDJSON
  `/api/chat` endpoint.
- Any provider that fails to stream falls back to the existing non-streaming
  request/response path — chat must never break because a server lacks SSE.
- llama.cpp appears in the provider dropdown as "llama.cpp (Local)" with base
  URL default `http://localhost:8080`, optional API key (for `--api-key`), and
  model listing via its OpenAI-compatible `/v1/models`.
- Settings shows a health-check indicator (server up / down) for llama.cpp.
- Persisted messages are unchanged: only the final assistant text is stored.

## Non-goals

- No on-device inference (no bundling llama.cpp as a native library) — the app
  talks to a running `llama-server` over HTTP.
- No token-by-token persistence or resume of interrupted streams; the partial
  text of a failed stream is discarded (error message shown instead).
- No changes to the Isar-based repository (`IsarChatRepository`, currently
  unwired) — streaming is built into `LocalChatRepository`, the path in use.

## Constraints

- Local-first app; AI is the only networked feature. Nothing else changes.
- SSE parsing must be shared: OpenAI, OpenRouter, Custom, and llama.cpp all use
  OpenAI-style `data:` chunks (`chat.completion.chunk`). Claude uses its own
  event format; Ollama uses NDJSON. One parser per wire format.
- Riverpod state management; streaming state must live in providers so the
  existing `messagesProvider` invalidation pattern keeps working.

## Approaches considered

1. **Stream inside the repository (chosen)** — add
   `Stream<String> sendMessageStreaming(...)` to `ChatRepository`. The repo
   saves the user message, yields deltas as they arrive, and persists the final
   assistant message when the stream closes. Chat UI listens and renders the
   growing bubble. Persistence stays in one place; minimal architectural
   change; all providers benefit.
2. **Stream at the controller level** — `ChatActions` calls `AIChatService`
   directly, repo used only for persistence. Cleaner layering on paper but
   bypasses the repository abstraction and duplicates history assembly.
3. **No streaming, polish only** — cheapest, but doesn't meet the goal.

## Design

### `AIChatService`

- New method: `Stream<String> sendMessageStream(String message,
  {List<Map<String, String>> history})` per provider, using Dio response-type
  `ResponseType.stream`.
- Shared helper parses OpenAI-style SSE chunks → content deltas.
- Claude helper parses its `content_block_delta` events.
- Ollama helper parses NDJSON lines from `/api/chat`.
- On connection/parse failure before any delta, callers fall back to
  `sendMessage` (existing non-streaming path). Errors mid-stream surface as an
  error in the stream; the UI shows an error bubble state.
- New: `fetchLlamaCppModels()` → `GET {base}/v1/models` (OpenAI format).
- New: `pingLlamaCpp()` → `GET {base}/health` (llama-server endpoint), returns
  bool.

### Config (`ai_engine_provider.dart`)

- `AiProvider` gains `llamaCpp`.
- `AiEngineConfig` gains `llamaCppBaseUrl` (default `http://localhost:8080`),
  `llamaCppApiKey` (default `''`), `llamaCppModel` (default `''` — set from
  listing).
- Persisted via SharedPreferences keys `ai_llamacpp_url`, `ai_llamacpp_key`,
  `ai_llamacpp_model`; enum string `llamacpp`.

### Repository (`chat_repository.dart`, `chat_repository_local.dart`)

- `ChatRepository` gains `Stream<String> sendMessageStreaming(String threadId,
  String content)`.
- `LocalChatRepository.sendMessageStreaming`: save user message + thread
  title/update as today, then yield deltas from
  `service.sendMessageStream`; when the stream completes normally, persist the
  assembled assistant message (single write, as today).
- Existing `sendMessage` kept unchanged as the fallback used when a provider's
  stream isn't available.

### UI

- `ChatScreen`: when sending, insert a streaming placeholder bubble
  (`Message.isStreaming = true` in memory, not persisted) that grows as deltas
  arrive; `TypingIndicator` shows until the first delta. On error, the bubble
  shows the error text. Scroll-to-bottom follows new deltas.
- `AiEngineScreen`: adds "llama.cpp (Local)" dropdown item; when selected shows
  Base URL, API key (optional), model dropdown (from `/v1/models`), and a
  health-check row with a status dot + "Check" affordance.
- Fix in passing: Claude model field currently recreates a
  `TextEditingController` every build — give it a proper controller like the
  others.

## Left to the builder

- Exact SSE buffer/chunk-boundary handling details.
- Whether the health check polls automatically or only on demand (on demand is
  the default call).
- Debounce/throttle of UI updates if deltas arrive faster than a frame.
