import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:llamadart/llamadart.dart';

import '../core/local_engine/lemon_engine.dart';
import '../core/local_engine/llamadart_engine.dart';
import '../features/models/data/model_store.dart';
import 'ai_engine_provider.dart';

/// App-wide on-device engine, rebuilt (old instance disposed) whenever the
/// local model settings change.
final localEngineProvider = Provider<LemonEngine>((ref) {
  final settings = ref.watch(
    aiEngineProvider.select(
      (c) => (
        c.localContextSize,
        c.localThreads,
        c.localTemperature,
        c.localMaxTokens,
        c.localStoreDir,
      ),
    ),
  );
  final engine = LlamaDartEngine(
    modelParams: ModelParams(
      contextSize: settings.$1,
      numberOfThreads: settings.$2,
    ),
    generationParams: GenerationParams(
      temp: settings.$3,
      maxTokens: settings.$4,
    ),
    storeDirResolver: () => resolveStoreDir(settings.$5),
  );
  ref.onDispose(engine.dispose);
  return engine;
});
