# Local AI Engine Framework — On-Device (llamadart) — Design

Date: 2026-12-22
Status: Approved by user (chat, 2026-12-22)
Supersedes for implementation purposes: the vendored-C++ route in
`2026-11-25-local-engine-foundation.md` Plan 1 (kept as the long-term
layer-paging option behind the same interface). Streaming spec
`2026-02-05-streaming-and-llama-cpp-design.md` is dropped.

## Intent and why

Run local AI models **on-device inside the app** — no cloud API key, no
model server on a PC. The user explicitly dropped streaming: replies are
collected in full and stored as one message; the existing typing indicator
covers the wait.

## Goals

- A small framework (`lib/core/local_engine/`) to run GGUF models on-device:
  `LemonEngine` interface (`load` / `generate` / `stop` / `dispose` /
  `isReady`), a ChatML prompt builder with history trimming, and a model
  locator resolving `hf://` sources, file paths, and bundled assets.
- Backend: **llamadart 0.35.x** (pub.dev, verified publisher) — llama.cpp
  GGUF on Android + Windows, prebuilt runtimes via build hook, no
  NDK/CMake/submodule work on this machine. The interface keeps a future
  vendored llama.cpp backend (layer paging, Nov spec Plan 2) swappable.
- `AiProvider.local` ("Local (on-device)") in the existing AI engine
  settings, with a persisted model source and load/test status.
- Chat works end-to-end non-streaming through the existing
  `AIChatService` → `LocalChatRepository` path.

## Non-goals

- Token streaming into the UI (explicitly dropped).
- Custom layer paging / C++ bridge (later plan, same interface).
- Curated model catalog, device capability check, downloads UX (Plan 3/4).
- Tool-calling/agent actions (v1.5 per Nov spec).

## Constraints / environment facts (verified 2026-12-22)

- Flutter 3.47.9 stable, Dart 3.13.7, Java 21 — llamadart needs
  Flutter ≥3.38.6 / Dart ≥3.10.7: OK.
- SDK at `C:\Users\Dino\AppData\Local\Android\Sdk`; NDK 30.0.15729638 and
  CMake 3.22.1 installed (vendored route would need 30.0.16248370/3.31.5).
- No Android device/emulator attached; Windows desktop + Chrome available.
  E2E smoke therefore runs on Windows; Android verified by `flutter build
  apk --debug` only (honest limitation, documented in the plan).

## Approaches considered

1. **llamadart behind `LemonEngine` (chosen)** — fastest to running models,
   unit-testable with fakes, Windows-verifiable today. Tradeoff: 0.x API
   churn, contained behind our interface; first build downloads prebuilt
   native runtimes.
2. **Vendored llama.cpp + custom C bridge (Nov Plan 1)** — full control for
   layer paging later; tradeoff: submodule + toolchain installs + fragile
   Gradle native builds, slowest to a running model.
3. **`llama_cpp_dart` (pre-1.0)** — auto-bundled Android AAR; tradeoff:
   maintainers warn of a breaking API pass before 1.0, thinner track record.

## Design

### `lib/core/local_engine/`

- `lemon_engine.dart` — abstract `LemonEngine` + `EngineLoadException`:
  `Future<void> load(String modelSource)`, `Stream<String> generate(String prompt)`,
  `void stop()`, `void dispose()`, `bool get isReady`. Guards: generate
  before load / concurrent generate / use after dispose → `StateError`.
  (Stream at this layer is internal plumbing only; chat joins it.)
- `llamadart_engine.dart` — `LlamaDartEngine implements LemonEngine` wrapping
  llamadart's `LlamaEngine` (`LlamaModel(ModelSource.parse(source))`);
  `generate` maps llamadart text events to strings; busy/disposed guards
  mirror the interface contract.
- `chat_template.dart` — `buildChatPrompt(messages, {budgetChars})` ChatML,
  trims oldest beyond budget, always keeps the last user message, blank
  user message → empty prompt (contract from Nov Plan 1 Task 4).
- `model_locator.dart` — resolves a configured source to a llamadart-loadable
  source: `hf://…` passes through; `assets/…` extracts to app documents via
  `path_provider` (already a dependency); otherwise treated as a file path
  (missing file → `EngineLoadException`).

### Wiring

- `lib/providers/local_engine_provider.dart` — Riverpod singleton
  `localEngineProvider` (dispose on scope teardown).
- `ai_engine_provider.dart` — `AiProvider.local`, `localModelSource`
  (default `hf://unsloth/SmolLM2-135M-Instruct-GGUF/SmolLM2-135M-Instruct-Q2_K.gguf`),
  persisted as `ai_local_model_source`, enum string `local`, setter.
- `ai_chat_service.dart` — constructor gains optional injected `LemonEngine`;
  `local` case builds the ChatML prompt from history and joins
  `engine.generate(...)` into one reply string. Not-ready engine →
  `Exception('Local model not loaded. Open AI Engine settings and load a model.')`.
- `chat_repository_local.dart` — passes `ref.read(localEngineProvider)`;
  history already includes the new user message, so the local branch must
  not append it twice (fix in passing; other providers unaffected — they
  receive `history` minus the duplicate via the same call shape... see plan).
- `ai_engine_screen.dart` — "Local (on-device)" dropdown item; model source
  field; Load button with ready/error status text.

### Dependencies

- `llamadart: ^0.35.0` only. No NDK/CMake/submodule changes. `assets/models/`
  declared in pubspec for the optional bundled smoke asset (gitignored .gguf).

## Verification

- `flutter analyze` clean; unit tests: chat template (3 contract tests),
  engine guards with a fake native/engine layer, model locator.
- `flutter build apk --debug` produces the APK with llamadart runtimes.
- Windows desktop smoke: load default model, send a chat message, reply
  appears (no network after download). Android on-device E2E pending a
  device/emulator — stated plainly, not claimed.

## Left to the builder

- Exact llamadart 0.35 API call shapes (verified against pub.dev docs /
  package source at implementation time).
- Whether `generate` needs a max-tokens cap (default: llamadart default,
  revisit with real models in Plan 3).
