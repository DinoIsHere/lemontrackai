# AI Engine Settings Expansion — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Complete AI Engine settings — 6 new BYOK preset providers, OpenRouter OAuth-PKCE connect, local model settings (context/threads/temp/max-tokens), model store location, manager, catalog selection, and fetcher with progress.

**Architecture:** Phase 1 generalizes the OpenAI-compatible send path behind a preset table and adds PKCE OAuth + engine-params plumbing. Phase 2 adds a store/manager/catalog layer over llamadart’s own download/cache (`cacheDirectory`, `onProgress`) and splits the settings screen into section widgets.

**Tech Stack:** Flutter/Riverpod (existing), dio (existing), llamadart 0.35 (existing), new: `url_launcher`, `crypto`.

**Spec:** `docs/superpowers/specs/2026-12-22-ai-engine-settings-expansion-design.md`

## Global Constraints

- Existing providers/persisted keys unchanged; new keys prefixed `ai_`.
- No streaming; no hand-rolled downloader (llamadart owns download/resume).
- No invented tok/s numbers; catalog sizes labeled approximate.
- APK/Android E2E blocked by pre-existing isar issue — never claim it.
- Keep existing widget-test affordances: provider dropdown first, “Load model” button, “Model loaded” status.

## Review Focus

1. **Wrong/empty preset base URL or key** — clear error bubble, never a hang or silent empty reply. Pinned by Task 1 stub-server test (auth header + path asserted).
2. **OAuth code expired/wrong** — exchange error surfaced verbatim in dialog; no key saved. Pinned by Task 2 MockClient test.
3. **HF/URL fetch 404 or network drop** — progress stops, error shown, previously active model still loads. Pinned by Task 5 manager/active-pointer test (load failure path keeps old source).
4. **Deleting the active model** — active pointer cleared; chat surfaces the existing not-loaded error, no crash. Pinned by Task 4 store/manager test.
5. **Catalog JSON malformed** — empty catalog + error surface, screen still renders. Pinned by Task 5 parser test.
6. **Settings change mid-generation** — engine rebuild must not wedge or corrupt the in-flight reply (existing busy guards). Pinned by Task 3 provider-rebuild test at engine level (existing suite) + analyze.

---

### Task 1: BYOK preset providers (Gemini/Groq/Mistral/DeepSeek/xAI/Together)

**Files:**
- Modify: `lib/providers/ai_engine_provider.dart` (6 enum values; per-provider key+model fields, defaults, copyWith, persistence `ai_<id>_key/_model`, load/save enum strings, setters — follow existing pattern exactly)
- Modify: `lib/features/chat/data/ai_chat_service.dart` (preset table `presetFor(AiProvider)` → `(baseUrl, defaultModel)`; `_sendPreset`/`_fetchPresetModels` shared OpenAI-compatible path used by the 6 new providers; exhaustive switches gain cases)
- Modify: `lib/features/settings/presentation/ai_engine_screen.dart` (dropdown items + per-provider key/model sections following existing pattern)
- Test: `test/ai_provider_presets_test.dart`, `test/ai_chat_service_preset_test.dart`

**Interfaces:**
- Produces: `({String baseUrl, String defaultModel})? presetFor(AiProvider)` returning non-null exactly for the 6 new providers; config fields `<id>Key`/`<id>Model` per provider (e.g. `geminiKey`, `geminiModel`).

- [ ] **Step 1: Failing tests** — preset table: all 6 baseUrls/defaults exact; stub `HttpServer` test: config(provider: groq preset) send asserts POST `/v1/chat/completions`… (server binds root; assert path + `Authorization: Bearer` + model in body) and returns joined reply; missing key → throws.
- [ ] **Step 2: Run → FAIL.**
- [ ] **Step 3: Implement** provider fields + preset path (generalize `_sendCustom` body; keep Custom behavior identical).
- [ ] **Step 4: Run → PASS.** Commit: `feat: add Gemini/Groq/Mistral/DeepSeek/xAI/Together BYOK presets`.

### Task 2: OpenRouter OAuth-PKCE connect

**Files:**
- Create: `lib/features/settings/data/openrouter_oauth.dart`
- Modify: `pubspec.yaml` (`url_launcher`, `crypto`), `android/app/src/main/AndroidManifest.xml` (`<queries>` https VIEW intent; verify INTERNET permission present)
- Modify: `lib/features/settings/presentation/ai_engine_screen.dart` (Connect button + code dialog, OpenRouter section only)
- Test: `test/openrouter_oauth_test.dart`, extend `test/ai_engine_screen_test.dart`

**Interfaces:**
- Produces: `({String verifier, String challenge}) generatePkcePair([List<int> Function(int)? randomBytes])`; `String buildOpenRouterAuthUrl(String challenge)` (headless: no callback_url, `key_label=LemonTrack`); `Future<String> exchangeOpenRouterCode({required String code, required String verifier, http.Client? client})` → key, throws `Exception` with server message on failure.
- UI consumes: auth URL via injected `Future<bool> Function(Uri)` launcher defaulting to `launchUrl(mode: externalApplication)`; dialog returns pasted code; success → `setOpenRouterKey`, status text.

- [ ] **Step 1: Failing tests** — RFC 7636 test vector (verifier → known challenge); auth URL contains challenge/method/label and no callback_url; exchange via `MockClient` returns key on 200, throws containing server error on 403.
- [ ] **Step 2: Run → FAIL.**
- [ ] **Step 3: Implement** service + UI wiring.
- [ ] **Step 4: Run → PASS** (+ widget test: Connect button visible for OpenRouter, tap opens dialog). Commit: `feat: OpenRouter OAuth-PKCE connect`.

### Task 3: Local model settings plumbing (context/threads/temp/maxTokens + load progress)

**Files:**
- Modify: `lib/providers/ai_engine_provider.dart` (`localContextSize=4096`, `localThreads=0`, `localTemperature=0.7`, `localMaxTokens=4096` + persistence/setters)
- Modify: `lib/core/local_engine/lemon_engine.dart` (`load(source, {LocalLoadProgress? onProgress})`, typedef `void Function(int receivedBytes, int? totalBytes)`; guarded pass-through)
- Modify: `lib/core/local_engine/llamadart_engine.dart` (constructor `{ModelParams modelParams, GenerationParams generationParams, String? cacheDirectory}`; load passes params/download/onProgress mapping `ModelDownloadProgress`→ints; generate passes generationParams)
- Modify: `lib/providers/local_engine_provider.dart` (watch local-settings slice; rebuild engine with params on change)
- Modify: `lib/features/chat/data/ai_chat_service.dart` (`_sendLocal` load call unchanged signature-wise)
- Modify: `lib/features/settings/presentation/ai_engine_screen.dart` (Local section: context/threads/maxTokens dropdowns + temperature slider)
- Test: extend `test/lemon_engine_test.dart` (progress callback forwarded; params reach fake backend via subclass hook recording), `test/ai_engine_config_test.dart` (defaults)

**Interfaces:**
- Consumes: verified llamadart signatures (`ModelDownloadProgressCallback`, `GenerationParams(temp:, maxTokens:)`).
- Produces: `LlamaDartEngine({ModelParams modelParams = const ModelParams(), GenerationParams generationParams = const GenerationParams(), String? cacheDirectory})`.

- [ ] **Step 1: Failing tests** — config defaults; fake guarded engine records onProgress invocation during load.
- [ ] **Step 2: Run → FAIL.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run → PASS.** Commit: `feat: local model settings (context/threads/temp/maxTokens) plumbed to llamadart`.

### Task 4: Model store + manager

**Files:**
- Create: `lib/features/models/data/model_store.dart`
- Create: `lib/providers/model_manager_provider.dart`
- Modify: `lib/providers/ai_engine_provider.dart` (`localStoreDir` ''=default + persistence/setter)
- Modify: `lib/providers/local_engine_provider.dart` (pass resolved store dir as cacheDirectory — resolution needs async documents dir: resolve in provider via future cache; builder settles sync/async shape, keep `LocalModelStore` owning resolution)
- Modify: `lib/core/local_engine/model_locator.dart` (installed-models dir param already via documentsDir; no change expected beyond docs)
- Test: `test/model_store_test.dart`

**Interfaces:**
- Produces: `class InstalledModel {name, path, sizeBytes}`; `Future<Directory> resolveStoreDir(String override)`; `Future<List<InstalledModel>> listInstalled(Directory dir)` (recursive *.gguf); `Future<void> deleteInstalled(String path)`; `Future<int> storeTotalBytes(Directory dir)`; `installedModelsProvider` StateNotifier with `refresh()`, `delete(path)` (clears `localModelSource` if it pointed at path via callback into aiEngineProvider — builder wires so manager has no UI deps).

- [ ] **Step 1: Failing tests** — temp-dir fixtures: nested scan finds 2 gguf + ignores others, sizes exact; delete removes file; total sums.
- [ ] **Step 2: Run → FAIL.** **Step 3: Implement.** **Step 4: Run → PASS.**
- [ ] **Step 5: Commit:** `feat: local model store + manager`.

### Task 5: Catalog + fetcher

**Files:**
- Create: `assets/catalog/models.json` (5–6 entries, HF URLs verified by HEAD request at build time)
- Create: `lib/features/models/domain/catalog.dart` (entry + parser, Plan 3 adapted)
- Modify: `pubspec.yaml` (asset declared)
- Modify: settings Local section (catalog list + Fetch + disclosure dialog + custom-source fetcher field + progress bar) — section split happens in Task 6; builder may place UI here and Task 6 only restructures files.
- Test: `test/model_catalog_test.dart`

**Interfaces:**
- Produces: `CatalogEntry{id,name,source,sizeBytes,paramsB,quant,minRamMb}`; `List<CatalogEntry> parseCatalog(String json)` (malformed → throws `CatalogException`; UI catches → empty list + error text).

- [ ] **Step 1: Verify catalog URLs** (HEAD each HF resolve URL; fix file names until 200). Write seed JSON.
- [ ] **Step 2: Failing parser tests** (valid/multi-entry; malformed throws; unknown fields ignored).
- [ ] **Step 3: Run → FAIL. Implement parser.**
- [ ] **Step 4: Fetcher UI**: disclosure dialog (size or “unknown” + Wi-Fi note) → `engine.load(source, onProgress:)` → set active source → manager refresh. Progress state local to section widget.
- [ ] **Step 5: Run → PASS.** Commit: `feat: model catalog + fetcher with disclosure and progress`.

### Task 6: Settings screen split + manager/store UI

**Files:**
- Create: `lib/features/settings/presentation/ai_engine/connections_section.dart`
- Create: `lib/features/settings/presentation/ai_engine/local_model_section.dart`
- Modify: `lib/features/settings/presentation/ai_engine_screen.dart` (composer: AppBar + provider dropdown + sections; controllers move into sections)
- Test: extend `test/ai_engine_screen_test.dart` (local section: store path shown, manager rows from fake store provider, context dropdown persists)

**Interfaces:**
- Consumes: Tasks 1–5. Produces: sectioned screen; manager rows `[Use] [Delete]`; store field (override path + Reset); model settings controls (from Task 3, relocated).

- [ ] **Step 1: Failing widget tests** for store-path display + manager row actions (fake providers).
- [ ] **Step 2: Run → FAIL. Step 3: Implement split** (behavior-preserving for existing tests).
- [ ] **Step 4: Full suite + analyze.** Commit: `refactor: split AI engine settings into connections/local sections with store+manager UI`.

### Task 7: Verification

- [ ] `flutter analyze && flutter test` clean.
- [ ] CLI smoke (throwaway, deleted): load default model with `ModelParams(contextSize: 2048)` via `LlamaDartEngine` → reply generated (proves params plumbing). Catalog URL HEAD results recorded in ledger.
- [ ] Note APK/Android E2E still blocked (isar pre-existing). Commit docs/ledger only if fixes needed.

## Self-review

- Spec coverage: presets T1, OAuth T2, model settings T3, store/manager T4, catalog/fetcher T5, screen structure T6, verification T7. Non-goals respected (no capability scan, no picker, no extra OAuth).
- Type consistency: `localModelSource`, `Load model`/`Model loaded` strings, `LemonEngine.load` progress typedef used identically T3/T5.
- Review Focus: each pinned (T1 stub server, T2 MockClient, T4 store tests, T5 parser; #3/#6 via existing guards + T5 failure-keeps-source behavior).
- Proportion: plan ≈ 1.6× spec; signatures + test contracts, no transcripts.
