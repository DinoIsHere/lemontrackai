import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/core/local_engine/lemon_engine.dart';
import 'package:lemontrackai/features/chat/data/ai_chat_service.dart';
import 'package:lemontrackai/providers/ai_engine_provider.dart';

class FakeLemonEngine implements LemonEngine {
  String? loadedSourceArg;
  String? lastPrompt;
  bool _ready = false;

  @override
  bool get isReady => _ready;

  @override
  String? get loadedSource => loadedSourceArg;

  @override
  Future<void> load(String modelSource, {LocalLoadProgress? onProgress}) async {
    loadedSourceArg = modelSource;
    _ready = true;
  }

  @override
  Stream<String> generate(String prompt) {
    lastPrompt = prompt;
    return Stream<String>.fromIterable(const ['Hel', 'lo']);
  }

  @override
  void stop() {}

  @override
  Future<void> unload() async {}

  @override
  void dispose() {}
}

void main() {
  const source = 'hf://unsloth/SmolLM2-135M-Instruct-GGUF/SmolLM2-135M-Instruct-Q2_K.gguf';

  test('local case loads model, joins tokens, prompt has user text once', () async {
    final engine = FakeLemonEngine();
    final service = AIChatService(
      const AiEngineConfig(provider: AiProvider.local, localModelSource: source),
      localEngine: engine,
    );

    final reply = await service.sendMessage(
      'final question',
      history: const [
        {'role': 'user', 'content': 'earlier question'},
        {'role': 'assistant', 'content': 'earlier answer'},
      ],
    );

    expect(reply, 'Hello');
    expect(engine.loadedSourceArg, source);
    expect(engine.lastPrompt, contains('earlier question'));
    expect(engine.lastPrompt, contains('earlier answer'));
    final occurrences = 'final question'
        .allMatches(engine.lastPrompt!)
        .length;
    expect(occurrences, 1);
    expect(engine.lastPrompt, endsWith('<|im_start|>assistant\n'));
  });

  test('local case without engine throws a settings-pointing error', () async {
    final service = AIChatService(
      const AiEngineConfig(provider: AiProvider.local, localModelSource: source),
    );
    await expectLater(
      service.sendMessage('hi'),
      throwsA(predicate((e) => e.toString().contains('Local model not loaded'))),
    );
  });
}
