import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/providers/ai_engine_provider.dart';
import 'package:lemontrackai/providers/shared_prefs_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('a save racing the initial load cannot clobber saved prefs', () async {
    SharedPreferences.setMockInitialValues({
      'ai_openai_key': 'saved-openai',
      'ai_claude_key': 'saved-claude',
    });
    final gate = Completer<SharedPreferences>();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWith((ref) => gate.future),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(aiEngineProvider.notifier);
    // User types before the async prefs load lands.
    notifier.setOpenAiKey('typed');
    final prefs = await SharedPreferences.getInstance();
    gate.complete(prefs);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    // A later save must persist the loaded claude key, not the default ''.
    notifier.setOpenAiModel('some-model');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(prefs.getString('ai_claude_key'), 'saved-claude');
  });

  test('localModelSource defaults to the smoke HF model', () {
    const config = AiEngineConfig(provider: AiProvider.local);
    expect(
      config.localModelSource,
      'hf://unsloth/SmolLM2-135M-Instruct-GGUF/SmolLM2-135M-Instruct-Q2_K.gguf',
    );
  });

  test('local model settings default to llamadart-friendly values', () {
    const config = AiEngineConfig();
    expect(config.localContextSize, 4096);
    expect(config.localThreads, 0);
    expect(config.localTemperature, 0.7);
    expect(config.localMaxTokens, 4096);
    final updated = config.copyWith(
      localContextSize: 2048,
      localThreads: 4,
      localTemperature: 1.2,
      localMaxTokens: 512,
    );
    expect(updated.localContextSize, 2048);
    expect(updated.localThreads, 4);
    expect(updated.localTemperature, 1.2);
    expect(updated.localMaxTokens, 512);
  });

  test('copyWith updates localModelSource', () {
    const config = AiEngineConfig();
    final updated = config.copyWith(localModelSource: 'hf://x/y.gguf');
    expect(updated.localModelSource, 'hf://x/y.gguf');
    expect(config.localModelSource, isNot('hf://x/y.gguf'));
  });
}
