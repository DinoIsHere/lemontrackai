# Local AI Engine Framework (llamadart, non-streaming) — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Run GGUF models on-device via llamadart behind an injectable `LemonEngine` interface, wired into chat as `AiProvider.local` with full-reply (non-streaming) responses.

**Architecture:** `lib/core/local_engine/` holds the backend-agnostic framework (engine guards, ChatML template, model locator) plus one llamadart backend. Riverpod exposes a singleton engine; `AIChatService` routes the `local` provider through it and joins token events into one reply string; settings UI loads/tests the configured model.

**Tech Stack:** Flutter 3.47.9 / Dart 3.13.7, Riverpod (existing), `llamadart: ^0.35.0` (new), `path_provider` (existing).

**Spec:** `docs/superpowers/specs/2026-12-22-local-engine-framework-design.md`

## Global Constraints

- No streaming into the UI: chat stores one complete assistant message; existing `TypingIndicator` covers the wait.
- No NDK/CMake/submodule changes; the only new dependency is `llamadart: ^0.35.0`.
- Default model source: `hf://unsloth/SmolLM2-135M-Instruct-GGUF/SmolLM2-135M-Instruct-Q2_K.gguf`.
- Android-only product target per Nov spec, but verification runs on Windows desktop (no device/emulator attached 2026-12-22); Android verified by APK build only — never claim on-device E2E that did not run.
- Follow existing patterns: providers in `lib/providers/`, persisted keys prefixed `ai_`.

## Review Focus

1. **Model file missing/moved at load** — clear error state, not a crash or hang. Pinned by Task 3 locator test + Task 2 load-failure test.
2. **Second generate while generating** — rejected with `StateError`, tokens never interleave. Pinned by Task 2 concurrent-generate test.
3. **Engine used after dispose** — `StateError`, never native use-after-free. Pinned by Task 2 use-after-dispose test.
4. **Blank user message** — empty prompt, no native call. Pinned by Task 1 template test.
5. **History longer than context budget** — oldest trimmed, last user message always kept. Pinned by Task 1 template test.
6. **Duplicate last user message in payload** (pre-existing bug in `LocalChatRepository` + `AIChatService` append contract) — prompt sent to the model contains the current user text exactly once. Pinned by Task 4 service test.

---

### Task 1: ChatML prompt builder

**Files:**
- Create: `lib/core/local_engine/chat_template.dart`
- Test: `test/chat_template_test.dart`

**Interfaces:**
- Produces: `String buildChatPrompt(List<({String role, String content})> messages, {int budgetChars = 6000})` — ChatML with system prompt, trims oldest past budget, always keeps last user message; blank last user message → `''`.

- [ ] **Step 1: Write the failing test** — the three contract tests from Nov Plan 1 Task 4 (formats ChatML + ends with `<|im_start|>assistant\n`; blank user message yields `''`; trims oldest beyond budget keeping `final question`).
- [ ] **Step 2: Run to verify failure** — `flutter test test/chat_template_test.dart` → FAIL (file missing).
- [ ] **Step 3: Implement `buildChatPrompt`** — system line first, then `<|im_start|>{role}\n{content}<|im_end|>` per message; while total length > budget and more than the last message remains, drop the oldest non-system message.
- [ ] **Step 4: Run to verify pass** — `flutter test test/chat_template_test.dart` → PASS.
- [ ] **Step 5: Commit** — `feat: ChatML prompt builder for local engine`.

### Task 2: LemonEngine interface + guards (fake-tested) + llamadart backend

**Files:**
- Create: `lib/core/local_engine/lemon_engine.dart`
- Create: `lib/core/local_engine/llamadart_engine.dart`
- Modify: `pubspec.yaml` (add `llamadart: ^0.35.0`)
- Test: `test/lemon_engine_test.dart`

**Interfaces:**
- Produces:
  - `abstract class LemonEngine { Future<void> load(String modelSource); Stream<String> generate(String prompt); void stop(); void dispose(); bool get isReady; }`
  - `class EngineLoadException implements Exception { final String message; }`
  - `abstract class GuardedLemonEngine implements LemonEngine` — owns ready/busy/disposed guards; subclasses implement `Future<void> loadModel(String source)`, `Stream<String> generateTokens(String prompt)`, `void disposeModel()`. `generate` before load, concurrent generate, and use after dispose throw `StateError`; `dispose` frees exactly once.
  - `class LlamaDartEngine extends GuardedLemonEngine` — wraps llamadart `LlamaEngine.load(LlamaModel(ModelSource.parse(resolvedSource)))`; `generateTokens` calls the llamadart streaming API (verify exact 0.35 call shape in the fetched package source / pub.dev docs before writing; map text events to `String`).

- [ ] **Step 1: Add dependency + fetch** — `flutter pub add llamadart:^0.35.0`; confirm the resolved version and read its generation API from the pub cache.
- [ ] **Step 2: Write failing tests** with `FakeEngine extends GuardedLemonEngine` (records calls, emits fixed tokens, configurable load failure): load→generate emits tokens in order; init failure throws `EngineLoadException` and `isReady == false`; concurrent generate throws `StateError`; use after dispose throws `StateError`.
- [ ] **Step 3: Run to verify failure** — `flutter test test/lemon_engine_test.dart` → FAIL.
- [ ] **Step 4: Implement** `lemon_engine.dart` (guards via a single-subscription `StreamController` fed by the backend subscription; `stop()` cancels the subscription and closes) and `llamadart_engine.dart` (thin adapter; load errors wrapped in `EngineLoadException`).
- [ ] **Step 5: Run to verify pass** — `flutter test test/lemon_engine_test.dart` → PASS.
- [ ] **Step 6: Commit** — `feat: LemonEngine interface with guards + llamadart backend`.

### Task 3: Model locator

**Files:**
- Create: `lib/core/local_engine/model_locator.dart`
- Test: `test/model_locator_test.dart`

**Interfaces:**
- Consumes: `EngineLoadException` (Task 2).
- Produces: `Future<String> resolveModelSource(String source, {Directory? documentsDir})` — `hf://…` returned unchanged; `assets/…` copied from rootBundle into `documentsDir` (default: `getApplicationDocumentsDirectory()`) and the file path returned; any other value treated as a file path, returned as-is if it exists, else throws `EngineLoadException`.

- [ ] **Step 1: Write failing tests** — hf passthrough; missing file path throws `EngineLoadException`; existing temp file path returns unchanged (asset branch covered by code path + manual Windows smoke, rootBundle mocking is disproportionate here).
- [ ] **Step 2: Run to verify failure** → FAIL.
- [ ] **Step 3: Implement** per Interfaces.
- [ ] **Step 4: Run to verify pass** → PASS.
- [ ] **Step 5: Commit** — `feat: model locator for local engine sources`.

### Task 4: Provider wiring (`AiProvider.local`) + service + duplicate-history fix

**Files:**
- Create: `lib/providers/local_engine_provider.dart`
- Modify: `lib/providers/ai_engine_provider.dart` (enum `local`, `localModelSource` field/default/copyWith, persistence key `ai_local_model_source`, enum string `local`, `setLocalModelSource`)
- Modify: `lib/features/chat/data/ai_chat_service.dart` (optional injected `LemonEngine`; `local` case: resolve source → load if not ready or source changed → `buildChatPrompt` → join `generate` events)
- Modify: `lib/features/chat/data/local/chat_repository_local.dart` (pass `ref.read(localEngineProvider)`; build `history` excluding the just-added user message so the current text appears exactly once for every provider)
- Test: `test/ai_chat_service_local_test.dart`, `test/ai_engine_config_test.dart`

**Interfaces:**
- Consumes: `LemonEngine`, `buildChatPrompt`, `resolveModelSource`, `localEngineProvider`.
- Produces: `AIChatService(this.config, {LemonEngine? localEngine})`; local-case error when engine missing/not ready: `Exception('Local model not loaded. Open AI Engine settings and load a model.')` — thrown only after a load attempt fails, so the settings Load button and chat share one path.
- `localEngineProvider = Provider<LemonEngine>((ref) { final e = LlamaDartEngine(); ref.onDispose(e.dispose); return e; })`.

- [ ] **Step 1: Write failing tests** — config defaults (`localModelSource` default URI, `copyWith`); service local case with a fake engine: joined reply returned, prompt contains the user text exactly once, history messages present in order.
- [ ] **Step 2: Run to verify failure** → FAIL (enum/field/engine missing).
- [ ] **Step 3: Implement** per Interfaces. Exhaustive switches on `AiProvider` will flag every site — fix each.
- [ ] **Step 4: Run to verify pass** — `flutter test test/ai_chat_service_local_test.dart test/ai_engine_config_test.dart` → PASS.
- [ ] **Step 5: Commit** — `feat: wire on-device local provider into chat stack`.

### Task 5: Settings UI

**Files:**
- Modify: `lib/features/settings/presentation/ai_engine_screen.dart`
- Test: `test/ai_engine_screen_test.dart`

**Interfaces:**
- Consumes: `AiProvider.local`, `localModelSource`, `setLocalModelSource`, `localEngineProvider`, `resolveModelSource` (via engine load in Task 4's load path — the Load button calls the same `AIChatService`-shared helper or `engine.load(resolved)` directly; pick one, no duplicate logic).
- Produces: "Local (on-device)" dropdown item; when selected: model source text field (prefilled, persisted on change) + Load button showing `Ready` / error text / spinner.

- [ ] **Step 1: Write failing widget test** — pump `AiEngineScreen` in a `ProviderScope` with `SharedPreferences.setMockInitialValues({})`, override `localEngineProvider` with a fake; select "Local (on-device)"; assert the source field shows the default URI.
- [ ] **Step 2: Run to verify failure** → FAIL.
- [ ] **Step 3: Implement** per Interfaces, following the screen's existing per-provider field pattern (proper controllers, disposed in `dispose()`).
- [ ] **Step 4: Run to verify pass** → PASS.
- [ ] **Step 5: Commit** — `feat: local model settings in AI Engine screen`.

### Task 6: Build + smoke verification

**Files:**
- Modify: `pubspec.yaml` (`assets/models/` declared), `.gitignore` (`*.gguf`), `assets/models/README.md` (smoke asset + default HF source documented; no model in git)
- Modify: `lib/core/local_engine/llamadart_engine.dart` only if verification exposes a bug

**Interfaces:** Consumes Tasks 1–5 whole.

- [ ] **Step 1: Full checks** — `flutter analyze && flutter test` → clean.
- [ ] **Step 2: Android build** — `flutter build apk --debug` → APK built (llamadart native runtimes bundled). No device E2E claimed.
- [ ] **Step 3: Windows smoke** — `flutter run -d windows`; AI Engine → Local (on-device) → Load (downloads default model once); chat "Say hello in one sentence" → coherent reply stored as one message.
- [ ] **Step 4: Commit** — `feat: bundle smoke-model docs; verified local engine builds`.

## Self-review

- Spec coverage: framework files (T1–T3), backend choice (T2), provider/settings (T4–T5), non-streaming (T4 join), verification honesty (T6). Non-goals (paging/catalog/agent) correctly absent.
- Type consistency: `buildChatPrompt` record signature identical in T1/T4; `localModelSource` name identical in spec/T4/T5; engine method names identical everywhere.
- Review Focus: all six pinned by named tests in T1/T2/T3/T4.
- Proportion: plan ≈ 1.5× spec length; bodies are signatures + test contracts, not transcripts.
