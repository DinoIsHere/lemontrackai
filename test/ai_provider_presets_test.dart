import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/chat/data/ai_chat_service.dart';
import 'package:lemontrackai/providers/ai_engine_provider.dart';

void main() {
  test('preset table covers the six new BYOK providers exactly', () {
    // Bases carry NO trailing /v1: the shared helper appends
    // /v1/chat/completions (regression: double-/v1 404s).
    expect(presetFor(AiProvider.gemini)?.baseUrl,
        'https://generativelanguage.googleapis.com/v1beta/openai');
    expect(presetFor(AiProvider.gemini)?.defaultModel, 'gemini-2.5-flash');
    expect(presetFor(AiProvider.groq)?.baseUrl, 'https://api.groq.com/openai');
    expect(presetFor(AiProvider.groq)?.defaultModel,
        'llama-3.3-70b-versatile');
    expect(presetFor(AiProvider.mistral)?.baseUrl, 'https://api.mistral.ai');
    expect(presetFor(AiProvider.mistral)?.defaultModel, 'mistral-large-latest');
    expect(presetFor(AiProvider.deepseek)?.baseUrl, 'https://api.deepseek.com');
    expect(presetFor(AiProvider.deepseek)?.defaultModel, 'deepseek-chat');
    expect(presetFor(AiProvider.xai)?.baseUrl, 'https://api.x.ai');
    expect(presetFor(AiProvider.xai)?.defaultModel, 'grok-4');
    expect(presetFor(AiProvider.together)?.baseUrl,
        'https://api.together.xyz');
    final composed = {
      for (final p in [
        AiProvider.gemini,
        AiProvider.groq,
        AiProvider.mistral,
        AiProvider.deepseek,
        AiProvider.xai,
        AiProvider.together,
      ])
        '${presetFor(p)!.baseUrl}/v1/chat/completions',
    };
    expect(
      composed,
      {
        'https://generativelanguage.googleapis.com/v1beta/openai/v1/chat/completions',
        'https://api.groq.com/openai/v1/chat/completions',
        'https://api.mistral.ai/v1/chat/completions',
        'https://api.deepseek.com/v1/chat/completions',
        'https://api.x.ai/v1/chat/completions',
        'https://api.together.xyz/v1/chat/completions',
      },
    );
    expect(presetFor(AiProvider.together)?.defaultModel,
        'meta-llama/Llama-3.3-70B-Instruct-Turbo');

    for (final p in [
      AiProvider.openAi,
      AiProvider.claude,
      AiProvider.openRouter,
      AiProvider.custom,
      AiProvider.ollama,
      AiProvider.local,
    ]) {
      expect(presetFor(p), isNull, reason: '$p must not be a preset');
    }
  });

  test('preset provider config defaults match the table', () {
    expect(const AiEngineConfig(provider: AiProvider.gemini).geminiModel,
        'gemini-2.5-flash');
    expect(const AiEngineConfig(provider: AiProvider.groq).groqKey, '');
    expect(const AiEngineConfig(provider: AiProvider.deepseek).deepseekModel,
        'deepseek-chat');
    final updated =
        const AiEngineConfig().copyWith(xaiKey: 'k', togetherModel: 'm');
    expect(updated.xaiKey, 'k');
    expect(updated.togetherModel, 'm');
  });

  test('preset send without key throws a named error', () async {
    final service = AIChatService(const AiEngineConfig(provider: AiProvider.groq));
    await expectLater(
      service.sendMessage('hi'),
      throwsA(predicate((e) => e.toString().contains('Groq API key'))),
    );
  });
}
