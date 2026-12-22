import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/providers/ai_engine_provider.dart';

void main() {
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
