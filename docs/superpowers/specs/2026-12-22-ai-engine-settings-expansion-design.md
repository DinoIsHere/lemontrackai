# AI Engine Settings Expansion — Design

Date: 2026-12-22
Status: Approved by user (chat, 2026-12-22)
Builds on: `2026-12-22-local-engine-framework-design.md` (on-device engine)
Adapts: `2026-11-25-capability-and-models.md` Plan 3 (catalog/manager) to llamadart

## Intent and why

The AI Engine settings screen is now a single dropdown + one field per
provider. The user wants it to become the complete control surface for both
worlds:

- **Local models:** store location, fetcher (download by HF URI/URL with
  progress), manager (installed list, sizes, delete, set-active), selection
  (installed + catalog), and engine settings (context size, threads,
  temperature, max tokens).
- **Online BYOK:** keep existing providers, add more connections, and add a
  **sign-in connection** — OpenRouter OAuth-PKCE (official flow): user
  approves in browser, app exchanges the code for a ready API key. No
  manual key pasting from a dashboard.

## Goals

Phase 1 — connections + engine settings:
- New BYOK preset providers, all OpenAI-compatible wire format:
  Gemini, Groq, Mistral, DeepSeek, xAI, Together (existing OpenAI, Claude,
  OpenRouter, Custom, Ollama, Local untouched; persisted prefs compatible).
- OpenRouter OAuth-PKCE “Connect” (headless paste-code variant documented
  by OpenRouter for mobile/headless): generate verifier/challenge, open
  auth URL, paste code, exchange → save key.
- Local model settings persisted and plumbed to llamadart:
  `contextSize` (default 4096), `numberOfThreads` (0 = auto),
  `GenerationParams.temp` (default 0.7), `maxTokens` (default 4096).

Phase 2 — local store/manager/fetcher/selection:
- Store location: default `<documents>/models`, overridable directory
  (persisted); llamadart downloads land there via
  `ModelLoadOptions(cacheDirectory:)`.
- Manager: recursive `*.gguf` scan of the store → name/size/path;
  set-active (writes `localModelSource`), delete, total size, refresh.
- Selection: installed-model dropdown + bundled catalog
  (`assets/catalog/models.json`, entries carry `hf://` source, approx size,
  params/quant, min RAM — sizes labeled estimates).
- Fetcher: catalog entry or custom `hf://`/https URL → disclosure dialog
  (size if known + Wi-Fi advice) → load with live progress → set active,
  refresh manager. llamadart owns download/resume/checksum plumbing.

## Non-goals

- Device capability scan/matcher and tok/s claims (Plan 3 Tasks 2/5 device
  half) — catalog shows size/params only, no invented speed numbers.
- Directory picker UI (path field + validation only; Android app-private
  storage is the realistic target).
- Streaming, tool-calling, onboarding wizard (Plan 4).
- OAuth for providers other than OpenRouter (none offer an equivalent
  official key-minting flow for third-party apps today).

## Constraints (verified 2026-12-22)

- llamadart 0.35.0: `LlamaEngine.load(model, params:, download:, onProgress:)`,
  `ModelParams(contextSize, numberOfThreads)`,
  `GenerationParams(temp, maxTokens, topP, topK)`,
  `ModelDownloadProgress(receivedBytes, totalBytes)`,
  `ModelLoadOptions(cacheDirectory, sha256, …)`.
- OpenRouter OAuth (official docs): headless auth URL
  `https://openrouter.ai/auth?code_challenge=…&code_challenge_method=S256&key_label=LemonTrack`
  displays the code on-page (10-min expiry); exchange
  `POST https://openrouter.ai/api/v1/auth/keys {code, code_verifier, code_challenge_method}`
  → `{key}`.
- New deps: `url_launcher` (browser), `crypto` (SHA-256 for PKCE; already
  transitive via llamadart, now direct).
- APK build remains blocked by the pre-existing isar/AGP issue; verification
  = analyze + tests + CLI smoke where applicable. Android E2E still pending
  a device (stated plainly, never claimed).

## Approaches considered

1. **Phased-complete (chosen)** — Phase 1 connections/OAuth/settings,
   Phase 2 store/manager/catalog/fetcher; each phase green before the next.
2. **Big-bang** — everything in one pass; slowest to first verified state.
3. **Connections-only** — skips the local store/manager asks.

## Design

### Providers (Phase 1)

`AiProvider` gains `gemini, groq, mistral, deepseek, xai, together`, each
following the existing per-provider pattern (key + model fields, copyWith,
persistence keys `ai_<id>_key` / `ai_<id>_model`, setters). A static preset
table in `ai_chat_service.dart` maps provider → `(baseUrl, defaultModel)`:
Gemini `https://generativelanguage.googleapis.com/v1beta/openai`
(`gemini-2.5-flash`), Groq `https://api.groq.com/openai/v1`
(`llama-3.3-70b-versatile`), Mistral `https://api.mistral.ai/v1`
(`mistral-large-latest`), DeepSeek `https://api.deepseek.com/v1`
(`deepseek-chat`), xAI `https://api.x.ai/v1` (`grok-4`), Together
`https://api.together.xyz/v1` (`meta-llama/Llama-3.3-70B-Instruct-Turbo`).
All share one OpenAI-compatible send/list implementation (the existing
Custom code generalized); model listing via `GET /models` reuses the
settings refresh button. Default models are starting points only — the
model dropdown/fetch always wins.

### OpenRouter OAuth (Phase 1)

`lib/features/settings/data/openrouter_oauth.dart`:
- `generatePkcePair()` → `(verifier, challenge)` (32 random bytes,
  base64url; challenge = base64url(SHA-256(verifier))).
- `buildAuthUrl(challenge)` → headless auth URL with `key_label=LemonTrack`.
- `exchangeCode(code, verifier)` → API key (injectable http.Client).
UI: when OpenRouter is selected, “Connect with OpenRouter” opens the URL
(`url_launcher`, external application), then a dialog collects the pasted
code; success saves via `setOpenRouterKey` and shows status. Verifier kept
in screen state only, never persisted; codes expire in 10 min (dialog says
so). Android manifest gains a `<queries>` intent for https VIEW.

### Model settings (Phase 1)

`AiEngineConfig` gains `localContextSize` (4096), `localThreads` (0),
`localTemperature` (0.7), `localMaxTokens` (4096) + persistence/setters.
`LemonEngine.load` gains an optional progress callback
(`void Function(int receivedBytes, int? totalBytes)` — llamadart types stay
in the backend). `LlamaDartEngine` takes `ModelParams`/`GenerationParams`
constructor args and passes `download:` options through.
`localEngineProvider` watches the local-settings slice of `aiEngineProvider`
so changing settings rebuilds (and disposals) the engine; the repository’s
existing `ref.watch(aiEngineProvider)` recreates the repo with fresh config.

### Store + manager (Phase 2)

`lib/features/models/data/model_store.dart`:
- `resolveStoreDir([String? override])` → override or
  `<getApplicationDocumentsDirectory()>/models` (created on demand).
- `listInstalled(dir)` → recursive `*.gguf` files as
  `InstalledModel{name, path, sizeBytes}` sorted by name.
- `deleteModel(path)`, `totalSize(dir)`.
Config gains `localStoreDir` ('' = default). `LlamaDartEngine` receives the
resolved store dir and passes it as `cacheDirectory` for every load, so
HF/URL downloads land in the managed store and appear in the manager.
Riverpod `installedModelsProvider` (StateNotifier, `refresh()`).

### Catalog + fetcher (Phase 2)

`assets/catalog/models.json` (schemaVersion 1): entries
`{id, name, source (hf://…), sizeBytes (approx), paramsB, quant, minRamMb}`.
`CatalogEntry` + `loadCatalogFromJson` parser (unknown fields ignored;
malformed → empty catalog + surfaced error, never crash — Plan 3 Review
Focus #5 adapted). Seed entries verified against Hugging Face at build time
(URLs checked; sizes labeled “≈”).

Fetcher UI (in Local section): catalog rows with size/RAM + **Fetch**;
custom source field (hf:// or https URL). Fetch → disclosure dialog
(size or “unknown”, Wi-Fi advice, Confirm) → `engine.load(source,
onProgress:)` with progress bar → done: set `localModelSource`, refresh
manager, status text. Load errors surface verbatim (404s etc. — moves fast,
fails clearly).

### Settings screen structure (Phase 2)

`ai_engine_screen.dart` becomes a composer splitting into
`lib/features/settings/presentation/ai_engine/`:
`connections_section.dart` (provider dropdown + per-provider fields +
OAuth button), `local_model_section.dart` (selection, store, fetcher,
manager, model settings). Existing behavior/tests preserved: provider
dropdown first, “Load model” button and “Model loaded” status text remain.

## Verification

Per phase: `flutter analyze` clean, new unit/widget tests RED→GREEN,
full suite green. Catalog URLs HEAD-checked during build. CLI smoke with
non-default context size (e.g. 2048) proves params plumbing reaches
llamadart. APK/Android E2E: still blocked (isar) — documented, not claimed.

## Left to the builder

- Exact `ModelDownloadProgressCallback` signature and `GenerationParams`
  constructor param names (verify in fetched package source).
- Catalog entry file names/sizes (verify against HF; adjust names to real
  repo files, keep “≈” labeling).
- `url_launcher` Android queries/manifest details.
