import 'package:dio/dio.dart';
import '../../../core/local_engine/chat_template.dart';
import '../../../core/local_engine/lemon_engine.dart';
import '../../../core/local_engine/model_locator.dart';
import '../../../providers/ai_engine_provider.dart';
import 'ai_actions/ai_action.dart';
import 'ai_actions/ai_tool_loop.dart';

/// The single tool exposed to OpenAI-compatible providers for the
/// apply_action layer.
const Map<String, dynamic> applyActionTool = {
  'type': 'function',
  'function': {
    'name': 'apply_action',
    'description':
        'Perform an action in LemonTrack: manage assignments, schedule events, kanban cards, and time blocks.',
    'parameters': {
      'type': 'object',
      'properties': {
        'action': {'type': 'string'},
        'args': {'type': 'object'},
      },
      'required': ['action', 'args'],
    },
  },
};

/// Named BYOK presets: OpenAI-compatible providers with fixed base URLs.
/// Returns null for providers that are not presets.
({String label, String baseUrl, String defaultModel})? presetFor(
  AiProvider provider,
) {
  switch (provider) {
    case AiProvider.gemini:
      return (
        label: 'Gemini',
        baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai',
        defaultModel: 'gemini-2.5-flash',
      );
    case AiProvider.groq:
      return (
        label: 'Groq',
        baseUrl: 'https://api.groq.com/openai',
        defaultModel: 'llama-3.3-70b-versatile',
      );
    case AiProvider.mistral:
      return (
        label: 'Mistral',
        baseUrl: 'https://api.mistral.ai',
        defaultModel: 'mistral-large-latest',
      );
    case AiProvider.deepseek:
      return (
        label: 'DeepSeek',
        baseUrl: 'https://api.deepseek.com',
        defaultModel: 'deepseek-chat',
      );
    case AiProvider.xai:
      return (
        label: 'xAI',
        baseUrl: 'https://api.x.ai',
        defaultModel: 'grok-4',
      );
    case AiProvider.together:
      return (
        label: 'Together',
        baseUrl: 'https://api.together.xyz',
        defaultModel: 'meta-llama/Llama-3.3-70B-Instruct-Turbo',
      );
    default:
      return null;
  }
}

String _trimSlash(String url) =>
    url.endsWith('/') ? url.substring(0, url.length - 1) : url;

/// Shared OpenAI-compatible chat completion (preset providers + Custom).
Future<String> sendOpenAiCompatibleMessage(
  Dio dio, {
  required String baseUrl,
  required String apiKey,
  required String model,
  required String message,
  required List<Map<String, String>> history,
}) async {
  final messages = [
    ...history,
    {'role': 'user', 'content': message},
  ];
  final headers = <String, dynamic>{'Content-Type': 'application/json'};
  if (apiKey.isNotEmpty) {
    headers['Authorization'] = 'Bearer $apiKey';
  }
  final response = await dio.post(
    '${_trimSlash(baseUrl)}/v1/chat/completions',
    options: Options(headers: headers),
    data: {
      'model': model,
      'messages': messages,
      'temperature': 0.7,
      'stream': false,
    },
  );
  final data = response.data;
  final choices = data is Map ? data['choices'] : null;
  if (choices is! List || choices.isEmpty) {
    throw Exception('Unexpected response from model provider: no choices');
  }
  final messageMap = (choices.first as Map?)?['message'] as Map?;
  final content = messageMap?['content'];
  if (content is! String) {
    throw Exception('Unexpected response from model provider: empty content');
  }
  return content;
}

/// Shared `GET /v1/models` for OpenAI-compatible endpoints.
Future<List<String>> fetchOpenAiCompatibleModels(
  Dio dio, {
  required String baseUrl,
  required String apiKey,
}) async {
  final headers = <String, dynamic>{};
  if (apiKey.isNotEmpty) {
    headers['Authorization'] = 'Bearer $apiKey';
  }
  final response = await dio.get(
    '${_trimSlash(baseUrl)}/v1/models',
    options: Options(headers: headers),
  );
  final data = response.data['data'] as List? ?? [];
  final models = data.map((e) => e['id'].toString()).toList();
  if (models.isEmpty && response.data is List) {
    return (response.data as List).map((e) => e.toString()).toList();
  }
  models.sort();
  return models.toSet().toList();
}

class AIChatService {
  AIChatService(this.config, {this.localEngine});

  final AiEngineConfig config;
  final LemonEngine? localEngine;
  final _dio = Dio();

  Future<List<String>> fetchModels() async {
    switch (config.provider) {
      case AiProvider.openAi:
        return _fetchOpenAIModels();
      case AiProvider.openRouter:
        return _fetchOpenRouterModels();
      case AiProvider.custom:
        return _fetchCustomModels();
      case AiProvider.ollama:
        return _fetchOllamaModels();
      case AiProvider.claude:
        return [];
      case AiProvider.local:
        return [];
      case AiProvider.gemini:
      case AiProvider.groq:
      case AiProvider.mistral:
      case AiProvider.deepseek:
      case AiProvider.xai:
      case AiProvider.together:
        return _fetchPresetModels(config.provider);
    }
  }

  Future<String> sendMessage(String message, {List<Map<String, String>> history = const []}) async {
    switch (config.provider) {
      case AiProvider.openAi:
        return _sendOpenAI(message, history);
      case AiProvider.claude:
        return _sendClaude(message, history);
      case AiProvider.openRouter:
        return _sendOpenRouter(message, history);
      case AiProvider.custom:
        return _sendCustom(message, history);
      case AiProvider.ollama:
        return _sendOllama(message, history);
      case AiProvider.local:
        return _sendLocal(message, history);
      case AiProvider.gemini:
      case AiProvider.groq:
      case AiProvider.mistral:
      case AiProvider.deepseek:
      case AiProvider.xai:
      case AiProvider.together:
        return _sendPreset(config.provider, message, history);
    }
  }

  /// Raw completion for the apply_action tool loop: full message list
  /// (including 'system' and, for native flows, 'tool' entries) in, model
  /// response out. OpenAI-compatible providers get native tools when
  /// [nativeTools]; Claude/local ignore [nativeTools] and fall back to the
  /// prompt-based protocol (see buildAiSystemPrompt).
  Future<AiRawResponse> completeRaw(
    List<Map<String, dynamic>> messages, {
    required bool nativeTools,
  }) async {
    switch (config.provider) {
      case AiProvider.openAi:
        return _rawOpenAiCompatible(
          'https://api.openai.com',
          config.openAiKey,
          config.openAiModel,
          messages,
          nativeTools: nativeTools,
        );
      case AiProvider.openRouter:
        return _rawOpenAiCompatible(
          'https://openrouter.ai/api',
          config.openRouterKey,
          config.openRouterModel,
          messages,
          nativeTools: nativeTools,
          extraHeaders: {
            'HTTP-Referer': 'https://github.com/lemtrackai/lemontrackai',
            'X-Title': 'LemonTrack',
          },
        );
      case AiProvider.custom:
        return _rawOpenAiCompatible(
          config.customBaseUrl,
          config.customApiKey,
          config.customModel,
          messages,
          nativeTools: nativeTools,
        );
      case AiProvider.ollama:
        return _rawOpenAiCompatible(
          config.ollamaBaseUrl,
          '',
          config.ollamaModel,
          messages,
          nativeTools: nativeTools,
        );
      case AiProvider.gemini:
      case AiProvider.groq:
      case AiProvider.mistral:
      case AiProvider.deepseek:
      case AiProvider.xai:
      case AiProvider.together:
        final preset = presetFor(config.provider)!;
        final creds = _presetCredentials(config.provider);
        return _rawOpenAiCompatible(
          preset.baseUrl,
          creds.key,
          creds.model,
          messages,
          nativeTools: nativeTools,
        );
      case AiProvider.claude:
        return _rawClaude(messages);
      case AiProvider.local:
        return _rawLocal(messages);
    }
  }

  Future<AiRawResponse> _rawOpenAiCompatible(
    String baseUrl,
    String apiKey,
    String model,
    List<Map<String, dynamic>> messages, {
    required bool nativeTools,
    Map<String, String> extraHeaders = const {},
  }) async {
    final headers = <String, dynamic>{
      'Content-Type': 'application/json',
      ...extraHeaders,
    };
    if (apiKey.isNotEmpty) headers['Authorization'] = 'Bearer $apiKey';
    final response = await _dio.post(
      '${_trimSlash(baseUrl)}/v1/chat/completions',
      options: Options(headers: headers),
      data: {
        'model': model,
        'messages': messages,
        'temperature': 0.7,
        'stream': false,
        if (nativeTools) 'tools': [applyActionTool],
      },
    );
    final data = response.data;
    final choices = data is Map ? data['choices'] : null;
    if (choices is! List || choices.isEmpty) {
      throw Exception('Unexpected response from model provider: no choices');
    }
    final messageMap = (choices.first as Map?)?['message'] as Map? ?? {};
    final content = messageMap['content'];
    final text = content is String ? content : '';
    AiAction? nativeAction;
    String? toolCallId;
    Map<String, dynamic>? rawAssistantMessage;
    final parsed = parseActionFromToolCall(messageMap.cast<String, dynamic>());
    if (parsed.ok && parsed.action != null) {
      nativeAction = parsed.action;
      final calls = messageMap['tool_calls'] as List;
      toolCallId = ((calls.first as Map)['id'])?.toString();
      rawAssistantMessage = Map<String, dynamic>.from(messageMap);
    }
    return AiRawResponse(
      text,
      nativeAction: nativeAction,
      toolCallId: toolCallId,
      rawAssistantMessage: rawAssistantMessage,
    );
  }

  Future<AiRawResponse> _rawClaude(List<Map<String, dynamic>> messages) async {
    if (config.claudeKey.isEmpty) {
      throw Exception('Claude API key not configured');
    }
    final systemParts = <String>[];
    final chatMessages = <Map<String, dynamic>>[];
    for (final m in messages) {
      if (m['role'] == 'system') {
        systemParts.add(m['content']?.toString() ?? '');
      } else {
        chatMessages.add(m);
      }
    }
    final response = await _dio.post(
      'https://api.anthropic.com/v1/messages',
      options: Options(headers: {
        'x-api-key': config.claudeKey,
        'anthropic-version': '2023-06-13',
        'Content-Type': 'application/json',
      }),
      data: {
        'model': config.claudeModel,
        'max_tokens': 1024,
        if (systemParts.isNotEmpty) 'system': systemParts.join('\n\n'),
        'messages': chatMessages,
      },
    );
    final content = response.data['content'] as List;
    return AiRawResponse(content[0]['text'] as String);
  }

  Future<AiRawResponse> _rawLocal(List<Map<String, dynamic>> messages) async {
    final engine = localEngine;
    if (engine == null) {
      throw Exception(
        'Local model not loaded. Open AI Engine settings and load a model.',
      );
    }
    final resolved = await resolveModelSource(config.localModelSource);
    if (!engine.isReady || engine.loadedSource != resolved) {
      await engine.load(resolved);
    }
    final promptMessages = <({String role, String content})>[
      for (final m in messages)
        (role: m['role']?.toString() ?? 'user',
            content: m['content']?.toString() ?? ''),
    ];
    final prompt = buildChatPrompt(promptMessages);
    if (prompt.isEmpty) return const AiRawResponse('');
    final buffer = StringBuffer();
    await for (final token in engine.generate(prompt)) {
      buffer.write(token);
    }
    return AiRawResponse(buffer.toString());
  }

  ({String key, String model}) _presetCredentials(AiProvider provider) {
    switch (provider) {
      case AiProvider.gemini:
        return (key: config.geminiKey, model: config.geminiModel);
      case AiProvider.groq:
        return (key: config.groqKey, model: config.groqModel);
      case AiProvider.mistral:
        return (key: config.mistralKey, model: config.mistralModel);
      case AiProvider.deepseek:
        return (key: config.deepseekKey, model: config.deepseekModel);
      case AiProvider.xai:
        return (key: config.xaiKey, model: config.xaiModel);
      case AiProvider.together:
        return (key: config.togetherKey, model: config.togetherModel);
      default:
        return (key: '', model: '');
    }
  }

  Future<String> _sendPreset(
    AiProvider provider,
    String message,
    List<Map<String, String>> history,
  ) async {
    final preset = presetFor(provider)!;
    final creds = _presetCredentials(provider);
    if (creds.key.isEmpty) {
      throw Exception('${preset.label} API key not configured');
    }
    return sendOpenAiCompatibleMessage(
      _dio,
      baseUrl: preset.baseUrl,
      apiKey: creds.key,
      model: creds.model,
      message: message,
      history: history,
    );
  }

  Future<List<String>> _fetchPresetModels(AiProvider provider) {
    final preset = presetFor(provider)!;
    return fetchOpenAiCompatibleModels(
      _dio,
      baseUrl: preset.baseUrl,
      apiKey: _presetCredentials(provider).key,
    );
  }

  Future<String> _sendLocal(
    String message,
    List<Map<String, String>> history,
  ) async {
    final engine = localEngine;
    if (engine == null) {
      throw Exception(
        'Local model not loaded. Open AI Engine settings and load a model.',
      );
    }
    final resolved = await resolveModelSource(config.localModelSource);
    if (!engine.isReady || engine.loadedSource != resolved) {
      await engine.load(resolved);
    }
    final messages = <({String role, String content})>[
      for (final h in history)
        (role: h['role'] ?? 'user', content: h['content'] ?? ''),
      (role: 'user', content: message),
    ];
    final prompt = buildChatPrompt(messages);
    if (prompt.isEmpty) return '';
    final buffer = StringBuffer();
    await for (final token in engine.generate(prompt)) {
      buffer.write(token);
    }
    return buffer.toString();
  }

  Future<String> _sendOpenAI(String message, List<Map<String, String>> history) async {
    if (config.openAiKey.isEmpty) {
      throw Exception('OpenAI API key not configured');
    }
    final messages = [
      ...history,
      {'role': 'user', 'content': message},
    ];
    final response = await _dio.post(
      'https://api.openai.com/v1/chat/completions',
      options: Options(headers: {
        'Authorization': 'Bearer ${config.openAiKey}',
        'Content-Type': 'application/json',
      }),
      data: {
        'model': config.openAiModel,
        'messages': messages,
        'temperature': 0.7,
      },
    );
    return response.data['choices'][0]['message']['content'] as String;
  }

  Future<String> _sendClaude(String message, List<Map<String, String>> history) async {
    if (config.claudeKey.isEmpty) {
      throw Exception('Claude API key not configured');
    }
    final messages = [
      ...history,
      {'role': 'user', 'content': message},
    ];
    final response = await _dio.post(
      'https://api.anthropic.com/v1/messages',
      options: Options(headers: {
        'x-api-key': config.claudeKey,
        'anthropic-version': '2023-06-13',
        'Content-Type': 'application/json',
      }),
      data: {
        'model': config.claudeModel,
        'max_tokens': 1024,
        'messages': messages,
      },
    );
    final content = response.data['content'] as List;
    return content[0]['text'] as String;
  }

  Future<String> _sendOpenRouter(String message, List<Map<String, String>> history) async {
    if (config.openRouterKey.isEmpty) {
      throw Exception('OpenRouter API key not configured');
    }
    final messages = [
      ...history,
      {'role': 'user', 'content': message},
    ];
    final response = await _dio.post(
      'https://openrouter.ai/api/v1/chat/completions',
      options: Options(headers: {
        'Authorization': 'Bearer ${config.openRouterKey}',
        'HTTP-Referer': 'https://github.com/lemtrackai/lemontrackai',
        'X-Title': 'LemonTrack',
        'Content-Type': 'application/json',
      }),
      data: {
        'model': config.openRouterModel,
        'messages': messages,
        'temperature': 0.7,
      },
    );
    return response.data['choices'][0]['message']['content'] as String;
  }

  Future<String> _sendCustom(String message, List<Map<String, String>> history) async {
    return sendOpenAiCompatibleMessage(
      _dio,
      baseUrl: config.customBaseUrl,
      apiKey: config.customApiKey,
      model: config.customModel,
      message: message,
      history: history,
    );
  }

  Future<List<String>> _fetchOpenAIModels() async {
    if (config.openAiKey.isEmpty) return [];
    try {
      final response = await _dio.get(
        'https://api.openai.com/v1/models',
        options: Options(headers: {'Authorization': 'Bearer ${config.openAiKey}'}),
      );
      final data = response.data['data'] as List;
      final models = data.map((e) => e['id'].toString()).toList();
      models.sort();
      return models;
    } catch (e) {
      return [];
    }
  }

  Future<List<String>> _fetchOpenRouterModels() async {
    try {
      final response = await _dio.get('https://openrouter.ai/api/v1/models');
      final data = response.data['data'] as List;
      final models = data.map((e) => e['id'].toString()).toList();
      models.sort();
      return models;
    } catch (e) {
      return [];
    }
  }

  Future<List<String>> _fetchCustomModels() {
    return fetchOpenAiCompatibleModels(
      _dio,
      baseUrl: config.customBaseUrl,
      apiKey: config.customApiKey,
    );
  }

  Future<List<String>> _fetchOllamaModels() async {
    try {
      final baseUrl = config.ollamaBaseUrl.endsWith('/')
          ? config.ollamaBaseUrl.substring(0, config.ollamaBaseUrl.length - 1)
          : config.ollamaBaseUrl;
      final response = await _dio.get('$baseUrl/api/tags');
      final models = response.data['models'] as List? ?? [];
      final names = models.map((e) => e['name'].toString()).toList();
      names.sort();
      return names;
    } catch (e) {
      return [];
    }
  }

  Future<String> _sendOllama(String message, List<Map<String, String>> history) async {
    final messages = [
      ...history,
      {'role': 'user', 'content': message},
    ];
    final baseUrl = config.ollamaBaseUrl.endsWith('/')
        ? config.ollamaBaseUrl.substring(0, config.ollamaBaseUrl.length - 1)
        : config.ollamaBaseUrl;
    final response = await _dio.post(
      '$baseUrl/v1/chat/completions',
      options: Options(headers: {'Content-Type': 'application/json'}),
      data: {
        'model': config.ollamaModel,
        'messages': messages,
        'stream': false,
      },
    );
    return response.data['choices'][0]['message']['content'] as String;
  }
}
