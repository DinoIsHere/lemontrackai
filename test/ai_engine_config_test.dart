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

  test('copyWith updates localModelSource', () {
    const config = AiEngineConfig();
    final updated = config.copyWith(localModelSource: 'hf://x/y.gguf');
    expect(updated.localModelSource, 'hf://x/y.gguf');
    expect(config.localModelSource, isNot('hf://x/y.gguf'));
  });
}
