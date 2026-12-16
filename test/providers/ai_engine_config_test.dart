import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/providers/ai_engine_provider.dart';

void main() {
  test('activeModel follows the selected provider', () {
    expect(
      const AiEngineConfig(provider: AiProvider.ollama, ollamaModel: 'qwen2.5')
          .activeModel,
      'qwen2.5',
    );
    expect(
      const AiEngineConfig(provider: AiProvider.claude, claudeModel: 'claude-x')
          .activeModel,
      'claude-x',
    );
  });
}
