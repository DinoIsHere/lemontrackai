import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'shared_prefs_provider.dart';

enum AiProvider {
  openAi,
  claude,
  openRouter,
  custom,
  ollama,
  local,
  gemini,
  groq,
  mistral,
  deepseek,
  xai,
  together,
}

class AiEngineConfig {
  const AiEngineConfig({
    this.provider = AiProvider.openAi,
    this.openAiKey = '',
    this.openAiModel = 'gpt-4o-mini',
    this.claudeKey = '',
    this.claudeModel = 'claude-3-5-sonnet-latest',
    this.openRouterKey = '',
    this.openRouterModel = 'google/gemini-2.5-flash',
    this.customBaseUrl = 'http://localhost:8080',
    this.customApiKey = '',
    this.customModel = 'llama-3.1-8b-instruct',
    this.ollamaBaseUrl = 'http://localhost:11434',
    this.ollamaModel = 'llama3.2',
    this.localModelSource =
        'hf://unsloth/SmolLM2-135M-Instruct-GGUF/SmolLM2-135M-Instruct-Q2_K.gguf',
    this.localContextSize = 4096,
    this.localThreads = 0,
    this.localTemperature = 0.7,
    this.localMaxTokens = 4096,
    this.localStoreDir = '',
    this.geminiKey = '',
    this.geminiModel = 'gemini-2.5-flash',
    this.groqKey = '',
    this.groqModel = 'llama-3.3-70b-versatile',
    this.mistralKey = '',
    this.mistralModel = 'mistral-large-latest',
    this.deepseekKey = '',
    this.deepseekModel = 'deepseek-chat',
    this.xaiKey = '',
    this.xaiModel = 'grok-4',
    this.togetherKey = '',
    this.togetherModel = 'meta-llama/Llama-3.3-70B-Instruct-Turbo',
  });

  final AiProvider provider;
  final String openAiKey;
  final String openAiModel;
  final String claudeKey;
  final String claudeModel;
  final String openRouterKey;
  final String openRouterModel;
  final String customBaseUrl;
  final String customApiKey;
  final String customModel;
  final String ollamaBaseUrl;
  final String ollamaModel;
  final String localModelSource;
  final int localContextSize;
  final int localThreads;
  final double localTemperature;
  final int localMaxTokens;
  final String localStoreDir;
  final String geminiKey;
  final String geminiModel;
  final String groqKey;
  final String groqModel;
  final String mistralKey;
  final String mistralModel;
  final String deepseekKey;
  final String deepseekModel;
  final String xaiKey;
  final String xaiModel;
  final String togetherKey;
  final String togetherModel;

  AiEngineConfig copyWith({
    AiProvider? provider,
    String? openAiKey,
    String? openAiModel,
    String? claudeKey,
    String? claudeModel,
    String? openRouterKey,
    String? openRouterModel,
    String? customBaseUrl,
    String? customApiKey,
    String? customModel,
    String? ollamaBaseUrl,
    String? ollamaModel,
    String? localModelSource,
    int? localContextSize,
    int? localThreads,
    double? localTemperature,
    int? localMaxTokens,
    String? localStoreDir,
    String? geminiKey,
    String? geminiModel,
    String? groqKey,
    String? groqModel,
    String? mistralKey,
    String? mistralModel,
    String? deepseekKey,
    String? deepseekModel,
    String? xaiKey,
    String? xaiModel,
    String? togetherKey,
    String? togetherModel,
  }) {
    return AiEngineConfig(
      provider: provider ?? this.provider,
      openAiKey: openAiKey ?? this.openAiKey,
      openAiModel: openAiModel ?? this.openAiModel,
      claudeKey: claudeKey ?? this.claudeKey,
      claudeModel: claudeModel ?? this.claudeModel,
      openRouterKey: openRouterKey ?? this.openRouterKey,
      openRouterModel: openRouterModel ?? this.openRouterModel,
      customBaseUrl: customBaseUrl ?? this.customBaseUrl,
      customApiKey: customApiKey ?? this.customApiKey,
      customModel: customModel ?? this.customModel,
      ollamaBaseUrl: ollamaBaseUrl ?? this.ollamaBaseUrl,
      ollamaModel: ollamaModel ?? this.ollamaModel,
      localModelSource: localModelSource ?? this.localModelSource,
      localContextSize: localContextSize ?? this.localContextSize,
      localThreads: localThreads ?? this.localThreads,
      localTemperature: localTemperature ?? this.localTemperature,
      localMaxTokens: localMaxTokens ?? this.localMaxTokens,
      localStoreDir: localStoreDir ?? this.localStoreDir,
      geminiKey: geminiKey ?? this.geminiKey,
      geminiModel: geminiModel ?? this.geminiModel,
      groqKey: groqKey ?? this.groqKey,
      groqModel: groqModel ?? this.groqModel,
      mistralKey: mistralKey ?? this.mistralKey,
      mistralModel: mistralModel ?? this.mistralModel,
      deepseekKey: deepseekKey ?? this.deepseekKey,
      deepseekModel: deepseekModel ?? this.deepseekModel,
      xaiKey: xaiKey ?? this.xaiKey,
      xaiModel: xaiModel ?? this.xaiModel,
      togetherKey: togetherKey ?? this.togetherKey,
      togetherModel: togetherModel ?? this.togetherModel,
    );
  }
}

class AiEngineNotifier extends StateNotifier<AiEngineConfig> {
  AiEngineNotifier(this._ref) : super(const AiEngineConfig()) {
    _load();
  }

  final Ref _ref;

  static const _providerKey = 'ai_provider';
  static const _openAiKey = 'ai_openai_key';
  static const _openAiModelKey = 'ai_openai_model';
  static const _claudeKey = 'ai_claude_key';
  static const _claudeModelKey = 'ai_claude_model';
  static const _openRouterKey = 'ai_openrouter_key';
  static const _openRouterModelKey = 'ai_openrouter_model';
  static const _customBaseUrlKey = 'ai_custom_base_url';
  static const _customApiKey = 'ai_custom_api_key';
  static const _customModelKey = 'ai_custom_model';
  static const _ollamaUrlKey = 'ai_ollama_url';
  static const _ollamaModelKey = 'ai_ollama_model';
  static const _localModelSourceKey = 'ai_local_model_source';
  static const _localContextSizeKey = 'ai_local_context_size';
  static const _localThreadsKey = 'ai_local_threads';
  static const _localTemperatureKey = 'ai_local_temperature';
  static const _localMaxTokensKey = 'ai_local_max_tokens';
  static const _localStoreDirKey = 'ai_local_store_dir';
  static const _geminiKey = 'ai_gemini_key';
  static const _geminiModelKey = 'ai_gemini_model';
  static const _groqKey = 'ai_groq_key';
  static const _groqModelKey = 'ai_groq_model';
  static const _mistralKey = 'ai_mistral_key';
  static const _mistralModelKey = 'ai_mistral_model';
  static const _deepseekKey = 'ai_deepseek_key';
  static const _deepseekModelKey = 'ai_deepseek_model';
  static const _xaiKey = 'ai_xai_key';
  static const _xaiModelKey = 'ai_xai_model';
  static const _togetherKey = 'ai_together_key';
  static const _togetherModelKey = 'ai_together_model';

  static const _providerNames = {
    AiProvider.openAi: 'openai',
    AiProvider.claude: 'claude',
    AiProvider.openRouter: 'openrouter',
    AiProvider.custom: 'custom',
    AiProvider.ollama: 'ollama',
    AiProvider.local: 'local',
    AiProvider.gemini: 'gemini',
    AiProvider.groq: 'groq',
    AiProvider.mistral: 'mistral',
    AiProvider.deepseek: 'deepseek',
    AiProvider.xai: 'xai',
    AiProvider.together: 'together',
  };

  Future<void> _load() async {
    final prefs = await _ref.read(sharedPreferencesProvider.future);
    final providerStr = prefs.getString(_providerKey);
    var provider = AiProvider.openAi;
    for (final entry in _providerNames.entries) {
      if (providerStr == entry.value) provider = entry.key;
    }

    state = AiEngineConfig(
      provider: provider,
      openAiKey: prefs.getString(_openAiKey) ?? '',
      openAiModel: prefs.getString(_openAiModelKey) ?? 'gpt-4o-mini',
      claudeKey: prefs.getString(_claudeKey) ?? '',
      claudeModel: prefs.getString(_claudeModelKey) ?? 'claude-3-5-sonnet-latest',
      openRouterKey: prefs.getString(_openRouterKey) ?? '',
      openRouterModel: prefs.getString(_openRouterModelKey) ?? 'google/gemini-2.5-flash',
      customBaseUrl: prefs.getString(_customBaseUrlKey) ?? 'http://localhost:8080',
      customApiKey: prefs.getString(_customApiKey) ?? '',
      customModel: prefs.getString(_customModelKey) ?? 'llama-3.1-8b-instruct',
      ollamaBaseUrl: prefs.getString(_ollamaUrlKey) ?? 'http://localhost:11434',
      ollamaModel: prefs.getString(_ollamaModelKey) ?? 'llama3.2',
      localModelSource: prefs.getString(_localModelSourceKey) ??
          'hf://unsloth/SmolLM2-135M-Instruct-GGUF/SmolLM2-135M-Instruct-Q2_K.gguf',
      localContextSize: prefs.getInt(_localContextSizeKey) ?? 4096,
      localThreads: prefs.getInt(_localThreadsKey) ?? 0,
      localTemperature: prefs.getDouble(_localTemperatureKey) ?? 0.7,
      localMaxTokens: prefs.getInt(_localMaxTokensKey) ?? 4096,
      localStoreDir: prefs.getString(_localStoreDirKey) ?? '',
      geminiKey: prefs.getString(_geminiKey) ?? '',
      geminiModel: prefs.getString(_geminiModelKey) ?? 'gemini-2.5-flash',
      groqKey: prefs.getString(_groqKey) ?? '',
      groqModel: prefs.getString(_groqModelKey) ?? 'llama-3.3-70b-versatile',
      mistralKey: prefs.getString(_mistralKey) ?? '',
      mistralModel: prefs.getString(_mistralModelKey) ?? 'mistral-large-latest',
      deepseekKey: prefs.getString(_deepseekKey) ?? '',
      deepseekModel: prefs.getString(_deepseekModelKey) ?? 'deepseek-chat',
      xaiKey: prefs.getString(_xaiKey) ?? '',
      xaiModel: prefs.getString(_xaiModelKey) ?? 'grok-4',
      togetherKey: prefs.getString(_togetherKey) ?? '',
      togetherModel: prefs.getString(_togetherModelKey) ??
          'meta-llama/Llama-3.3-70B-Instruct-Turbo',
    );
  }

  Future<void> _save() async {
    final prefs = await _ref.read(sharedPreferencesProvider.future);
    await prefs.setString(_providerKey, _providerNames[state.provider]!);
    await prefs.setString(_openAiKey, state.openAiKey);
    await prefs.setString(_openAiModelKey, state.openAiModel);
    await prefs.setString(_claudeKey, state.claudeKey);
    await prefs.setString(_claudeModelKey, state.claudeModel);
    await prefs.setString(_openRouterKey, state.openRouterKey);
    await prefs.setString(_openRouterModelKey, state.openRouterModel);
    await prefs.setString(_customBaseUrlKey, state.customBaseUrl);
    await prefs.setString(_customApiKey, state.customApiKey);
    await prefs.setString(_customModelKey, state.customModel);
    await prefs.setString(_ollamaUrlKey, state.ollamaBaseUrl);
    await prefs.setString(_ollamaModelKey, state.ollamaModel);
    await prefs.setString(_localModelSourceKey, state.localModelSource);
    await prefs.setInt(_localContextSizeKey, state.localContextSize);
    await prefs.setInt(_localThreadsKey, state.localThreads);
    await prefs.setDouble(_localTemperatureKey, state.localTemperature);
    await prefs.setInt(_localMaxTokensKey, state.localMaxTokens);
    await prefs.setString(_localStoreDirKey, state.localStoreDir);
    await prefs.setString(_geminiKey, state.geminiKey);
    await prefs.setString(_geminiModelKey, state.geminiModel);
    await prefs.setString(_groqKey, state.groqKey);
    await prefs.setString(_groqModelKey, state.groqModel);
    await prefs.setString(_mistralKey, state.mistralKey);
    await prefs.setString(_mistralModelKey, state.mistralModel);
    await prefs.setString(_deepseekKey, state.deepseekKey);
    await prefs.setString(_deepseekModelKey, state.deepseekModel);
    await prefs.setString(_xaiKey, state.xaiKey);
    await prefs.setString(_xaiModelKey, state.xaiModel);
    await prefs.setString(_togetherKey, state.togetherKey);
    await prefs.setString(_togetherModelKey, state.togetherModel);
  }

  void setProvider(AiProvider provider) {
    state = state.copyWith(provider: provider);
    _save();
  }

  void setOpenAiKey(String v) {
    state = state.copyWith(openAiKey: v);
    _save();
  }

  void setOpenAiModel(String v) {
    state = state.copyWith(openAiModel: v);
    _save();
  }

  void setClaudeKey(String v) {
    state = state.copyWith(claudeKey: v);
    _save();
  }

  void setClaudeModel(String v) {
    state = state.copyWith(claudeModel: v);
    _save();
  }

  void setOpenRouterKey(String v) {
    state = state.copyWith(openRouterKey: v);
    _save();
  }

  void setOpenRouterModel(String v) {
    state = state.copyWith(openRouterModel: v);
    _save();
  }

  void setCustomBaseUrl(String v) {
    state = state.copyWith(customBaseUrl: v);
    _save();
  }

  void setCustomApiKey(String v) {
    state = state.copyWith(customApiKey: v);
    _save();
  }

  void setCustomModel(String v) {
    state = state.copyWith(customModel: v);
    _save();
  }

  void setOllamaBaseUrl(String v) {
    state = state.copyWith(ollamaBaseUrl: v);
    _save();
  }

  void setOllamaModel(String v) {
    state = state.copyWith(ollamaModel: v);
    _save();
  }

  void setLocalModelSource(String v) {
    state = state.copyWith(localModelSource: v);
    _save();
  }

  void setLocalContextSize(int v) {
    state = state.copyWith(localContextSize: v);
    _save();
  }

  void setLocalThreads(int v) {
    state = state.copyWith(localThreads: v);
    _save();
  }

  void setLocalTemperature(double v) {
    state = state.copyWith(localTemperature: v);
    _save();
  }

  void setLocalMaxTokens(int v) {
    state = state.copyWith(localMaxTokens: v);
    _save();
  }

  void setLocalStoreDir(String v) {
    state = state.copyWith(localStoreDir: v);
    _save();
  }

  void setGeminiKey(String v) {
    state = state.copyWith(geminiKey: v);
    _save();
  }

  void setGeminiModel(String v) {
    state = state.copyWith(geminiModel: v);
    _save();
  }

  void setGroqKey(String v) {
    state = state.copyWith(groqKey: v);
    _save();
  }

  void setGroqModel(String v) {
    state = state.copyWith(groqModel: v);
    _save();
  }

  void setMistralKey(String v) {
    state = state.copyWith(mistralKey: v);
    _save();
  }

  void setMistralModel(String v) {
    state = state.copyWith(mistralModel: v);
    _save();
  }

  void setDeepseekKey(String v) {
    state = state.copyWith(deepseekKey: v);
    _save();
  }

  void setDeepseekModel(String v) {
    state = state.copyWith(deepseekModel: v);
    _save();
  }

  void setXaiKey(String v) {
    state = state.copyWith(xaiKey: v);
    _save();
  }

  void setXaiModel(String v) {
    state = state.copyWith(xaiModel: v);
    _save();
  }

  void setTogetherKey(String v) {
    state = state.copyWith(togetherKey: v);
    _save();
  }

  void setTogetherModel(String v) {
    state = state.copyWith(togetherModel: v);
    _save();
  }
}

final aiEngineProvider =
    StateNotifierProvider<AiEngineNotifier, AiEngineConfig>((ref) {
  return AiEngineNotifier(ref);
});
