import 'dart:async';
import 'dart:io';

import 'package:llamadart/llamadart.dart';

import 'lemon_engine.dart';

/// [LemonEngine] backed by llamadart (llama.cpp GGUF on-device).
///
/// Uses llamadart's raw-prompt `generate` so the ChatML prompt built by
/// `chat_template.dart` is sent as-is, exactly as a future vendored
/// llama.cpp backend would receive it.
class LlamaDartEngine extends GuardedLemonEngine {
  LlamaDartEngine({
    this.modelParams = const ModelParams(),
    this.generationParams = const GenerationParams(),
    this.storeDirResolver,
  });

  final ModelParams modelParams;
  final GenerationParams generationParams;

  /// Resolves the model-store directory at load time (downloads land
  /// there). Null = llamadart's own default cache (CLI/tests). Injected
  /// by the provider layer so `core/` stays free of Flutter plugins.
  final Future<Directory> Function()? storeDirResolver;

  LlamaEngine? _engine;

  @override
  Future<void> loadModel(
    String modelSource,
    LocalLoadProgress? onProgress,
  ) async {
    final previous = _engine;
    _engine = null;
    if (previous != null) {
      try {
        await previous.dispose();
      } catch (_) {
        // Best-effort teardown of the replaced engine.
      }
    }
    String? cacheDir;
    if (storeDirResolver != null) {
      cacheDir = (await storeDirResolver!()).path;
    }
    try {
      _engine = await LlamaEngine.load(
        LlamaModel(ModelSource.parse(modelSource)),
        params: modelParams,
        download: cacheDir != null
            ? ModelLoadOptions(cacheDirectory: cacheDir)
            : ModelLoadOptions.defaults,
        onProgress: onProgress == null
            ? null
            : (progress) =>
                onProgress(progress.receivedBytes, progress.totalBytes),
      );
    } catch (e) {
      throw EngineLoadException(e.toString());
    }
  }

  @override
  Stream<String> generateTokens(String prompt) {
    final engine = _engine;
    if (engine == null) {
      throw const EngineLoadException('llamadart engine not loaded');
    }
    return engine.generate(prompt, params: generationParams);
  }

  @override
  void stopModel() {
    _engine?.cancelGeneration();
  }

  @override
  void disposeModel() {
    final engine = _engine;
    _engine = null;
    if (engine != null) {
      unawaited(() async {
        try {
          await engine.dispose();
        } catch (_) {
          // Teardown errors are unobservable; never leak them async.
        }
      }());
    }
  }
}
