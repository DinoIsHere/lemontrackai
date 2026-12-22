import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/models/data/model_store.dart';
import 'ai_engine_provider.dart';

/// Installed local models in the configured store.
class ModelManagerNotifier extends StateNotifier<AsyncValue<List<InstalledModel>>> {
  ModelManagerNotifier(this._ref) : super(const AsyncLoading()) {
    refresh();
  }

  final Ref _ref;

  Future<void> refresh() async {
    state = const AsyncLoading();
    try {
      final dir = await resolveStoreDir(
        _ref.read(aiEngineProvider).localStoreDir,
      );
      state = AsyncData(await listInstalled(dir));
    } catch (e, st) {
      state = AsyncError(e, st);
    }
  }

  /// Deletes [path]; clears the active model source if it pointed there.
  Future<void> delete(String path) async {
    await deleteInstalled(path);
    final notifier = _ref.read(aiEngineProvider.notifier);
    if (_ref.read(aiEngineProvider).localModelSource == path) {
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
