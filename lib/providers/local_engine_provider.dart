import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:llamadart/llamadart.dart';

import '../core/local_engine/lemon_engine.dart';
import '../core/local_engine/llamadart_engine.dart';
import '../features/models/data/model_store.dart';
import 'ai_engine_provider.dart';

/// App-wide on-device engine.
///
/// Rebuilt (old instance disposed) only when *model* settings change
/// (context size, threads, store dir). Temperature/max-tokens are
/// generation-only: they mutate the live engine via a listener so the
/// loaded model is never evicted by a slider tick.
final localEngineProvider = Provider<LemonEngine>((ref) {
  final modelSlice = ref.watch(
    aiEngineProvider.select(
      (c) => (c.localContextSize, c.localThreads, c.localStoreDir),
    ),
  );
  final initial = ref.read(aiEngineProvider);
  final engine = LlamaDartEngine(
    modelParams: ModelParams(
      contextSize: modelSlice.$1,
      numberOfThreads: modelSlice.$2,
    ),
    generationParams: GenerationParams(
      temp: initial.localTemperature,
      maxTokens: initial.localMaxTokens,
    ),
    storeDirResolver: () => resolveStoreDir(modelSlice.$3),
  );
  ref.listen(
    aiEngineProvider.select((c) => (c.localTemperature, c.localMaxTokens)),
    (_, s) {
      engine.generationParams = GenerationParams(temp: s.$1, maxTokens: s.$2);
    },
  );
  ref.onDispose(engine.dispose);
  return engine;
});
