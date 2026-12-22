import 'dart:async';

import 'package:llamadart/llamadart.dart';

import 'lemon_engine.dart';

/// [LemonEngine] backed by llamadart (llama.cpp GGUF on-device).
///
/// Uses llamadart's raw-prompt `generate` so the ChatML prompt built by
/// `chat_template.dart` is sent as-is, exactly as a future vendored
/// llama.cpp backend would receive it.
class LlamaDartEngine extends GuardedLemonEngine {
  LlamaEngine? _engine;

  @override
  Future<void> loadModel(String modelSource) async {
    final previous = _engine;
    _engine = null;
    if (previous != null) {
      try {
        await previous.dispose();
      } catch (_) {
        // Best-effort teardown of the replaced engine.
      }
    }
    try {
      _engine = await LlamaEngine.load(
        LlamaModel(ModelSource.parse(modelSource)),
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
    return engine.generate(prompt);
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
