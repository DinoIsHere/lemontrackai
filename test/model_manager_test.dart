import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/core/local_engine/lemon_engine.dart';
import 'package:lemontrackai/providers/ai_engine_provider.dart';
import 'package:lemontrackai/providers/local_engine_provider.dart';
import 'package:lemontrackai/providers/model_manager_provider.dart';
import 'package:lemontrackai/providers/shared_prefs_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _container() async {
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWith(
        (ref) async => SharedPreferences.getInstance(),
      ),
    ],
  );
  // Force notifier creation, then let AiEngineNotifier._load land.
  container.read(aiEngineProvider.notifier);
  await container.read(sharedPreferencesProvider.future);
  for (var i = 0; i < 50; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  return container;
}

Future<void> _waitFor(bool Function() condition) async {
  for (var i = 0; i < 100; i++) {
    if (condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

class RecordingEngine implements LemonEngine {
  bool unloaded = false;

  @override
  bool get isReady => true;

  @override
  String? get loadedSource => null;

  @override
  Future<void> load(String modelSource, {LocalLoadProgress? onProgress}) async {}

  @override
  Future<void> unload() async {
    unloaded = true;
  }

  @override
  Stream<String> generate(String prompt) => const Stream.empty();

  @override
  void stop() {}

  @override
  void dispose() {}
}

void main() {
  test('deleting an hf-sourced model clears the active pointer', () async {
    final tmp = await Directory.systemTemp.createTemp('lemon_mgr_');
    addTearDown(() => tmp.delete(recursive: true));
    final file = File('${tmp.path}/model-x.gguf');
    await file.writeAsBytes([1, 2, 3]);

    SharedPreferences.setMockInitialValues({
      'ai_provider': 'local',
      'ai_local_store_dir': tmp.path,
      'ai_local_model_source': 'hf://unsloth/X-GGUF/model-x.gguf',
    });
    final container = await _container();
    addTearDown(container.dispose);
    expect(
      container.read(aiEngineProvider).localModelSource,
      'hf://unsloth/X-GGUF/model-x.gguf',
    );

    final manager = container.read(modelManagerProvider.notifier);
    await manager.refresh();
    await manager.delete(file.path);

    expect(await file.exists(), isFalse);
    expect(container.read(aiEngineProvider).localModelSource, '');
  });

  test('deleting the active model unloads the engine first', () async {
    final tmp = await Directory.systemTemp.createTemp('lemon_mgr_unload_');
    addTearDown(() => tmp.delete(recursive: true));
    final file = File('${tmp.path}/active-model.gguf');
    await file.writeAsBytes([1, 2, 3]);

    SharedPreferences.setMockInitialValues({
      'ai_provider': 'local',
      'ai_local_store_dir': tmp.path,
      'ai_local_model_source': file.path,
    });
    final engine = RecordingEngine();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWith(
          (ref) async => SharedPreferences.getInstance(),
        ),
        localEngineProvider.overrideWithValue(engine),
      ],
    );
    addTearDown(container.dispose);
    container.read(aiEngineProvider.notifier);
    await container.read(sharedPreferencesProvider.future);
    for (var i = 0; i < 50; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(container.read(aiEngineProvider).localModelSource, file.path);

    await container.read(modelManagerProvider.notifier).delete(file.path);

    expect(engine.unloaded, isTrue);
    expect(await file.exists(), isFalse);
    expect(container.read(aiEngineProvider).localModelSource, '');
  });

  test('manager rescans when the store dir changes', () async {
    final dirA = await Directory.systemTemp.createTemp('lemon_store_a_');
    final dirB = await Directory.systemTemp.createTemp('lemon_store_b_');
    addTearDown(() => dirA.delete(recursive: true));
    addTearDown(() => dirB.delete(recursive: true));
    await File('${dirA.path}/a-model.gguf').writeAsBytes([1]);
    await File('${dirB.path}/b-model.gguf').writeAsBytes([1]);

    SharedPreferences.setMockInitialValues({
      'ai_provider': 'local',
      'ai_local_store_dir': dirA.path,
    });
    final container = await _container();
    addTearDown(container.dispose);

    final manager = container.read(modelManagerProvider.notifier);
    await manager.refresh();
    expect(
      container.read(modelManagerProvider).value?.map((m) => m.name),
      ['a-model.gguf'],
    );

    container.read(aiEngineProvider.notifier).setLocalStoreDir(dirB.path);
    await _waitFor(() {
      final models = container.read(modelManagerProvider).value;
      return models != null &&
          models.length == 1 &&
          models.first.name == 'b-model.gguf';
    });
    expect(
      container.read(modelManagerProvider).value?.map((m) => m.name),
      ['b-model.gguf'],
    );
  });
}
