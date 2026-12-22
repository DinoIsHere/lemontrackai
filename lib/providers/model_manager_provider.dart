import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/models/data/model_store.dart';
import 'ai_engine_provider.dart';

/// Installed local models in the configured store.
class ModelManagerNotifier extends StateNotifier<AsyncValue<List<InstalledModel>>> {
  ModelManagerNotifier(this._ref) : super(const AsyncLoading()) {
    // Follow store-dir changes (including the async prefs load landing
    // after construction) so the listing always matches the label.
    _ref.listen(
      aiEngineProvider.select((c) => c.localStoreDir),
      (prev, next) {
        if (prev != null && prev != next) refresh();
      },
    );
    refresh();
  }

  final Ref _ref;
  int _refreshGen = 0;

  Future<void> refresh() async {
    final gen = ++_refreshGen;
    state = const AsyncLoading();
    try {
      final dir = await resolveStoreDir(
        _ref.read(aiEngineProvider).localStoreDir,
      );
      final models = await listInstalled(dir);
      if (gen != _refreshGen) return; // superseded by a newer refresh
      state = AsyncData(models);
    } catch (e, st) {
      if (gen != _refreshGen) return;
      state = AsyncError(e, st);
    }
  }

  /// Deletes [path]; clears the active model source if it referred to
  /// that file (by path or by `hf://`/URL file name).
  Future<void> delete(String path) async {
    await deleteInstalled(path);
    final notifier = _ref.read(aiEngineProvider.notifier);
    if (sourceMatchesPath(_ref.read(aiEngineProvider).localModelSource, path)) {
      notifier.setLocalModelSource('');
    }
    await refresh();
  }

  void setActive(String path) {
    _ref.read(aiEngineProvider.notifier).setLocalModelSource(path);
  }
}

final modelManagerProvider =
    StateNotifierProvider<ModelManagerNotifier, AsyncValue<List<InstalledModel>>>(
  (ref) => ModelManagerNotifier(ref),
);
