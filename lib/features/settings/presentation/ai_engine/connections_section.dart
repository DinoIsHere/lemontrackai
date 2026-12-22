import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../features/chat/data/ai_chat_service.dart';
import '../../../../providers/ai_engine_provider.dart';
import '../../data/openrouter_oauth.dart';

/// Provider dropdown + per-provider connection fields (BYOK keys, local
/// server URLs, OpenRouter OAuth connect, model listing fetch).
class ConnectionsSection extends ConsumerStatefulWidget {
  const ConnectionsSection({super.key});

  @override
  ConsumerState<ConnectionsSection> createState() =>
      _ConnectionsSectionState();
}

class _ConnectionsSectionState extends ConsumerState<ConnectionsSection> {
  final _openAiKey = TextEditingController();
  final _claudeKey = TextEditingController();
  final _openRouterKey = TextEditingController();
  final _customBaseUrl = TextEditingController();
  final _customApiKey = TextEditingController();
  final _ollamaUrl = TextEditingController();
  final _geminiKey = TextEditingController();
  final _groqKey = TextEditingController();
  final _mistralKey = TextEditingController();
  final _deepseekKey = TextEditingController();
  final _xaiKey = TextEditingController();
  final _togetherKey = TextEditingController();
  List<String> _models = [];
  bool _loadingModels = false;

  @override
  void initState() {
    super.initState();
    final config = ref.read(aiEngineProvider);
    _openAiKey.text = config.openAiKey;
    _claudeKey.text = config.claudeKey;
    _openRouterKey.text = config.openRouterKey;
    _customBaseUrl.text = config.customBaseUrl;
    _customApiKey.text = config.customApiKey;
    _ollamaUrl.text = config.ollamaBaseUrl;
    _geminiKey.text = config.geminiKey;
    _groqKey.text = config.groqKey;
    _mistralKey.text = config.mistralKey;
    _deepseekKey.text = config.deepseekKey;
    _xaiKey.text = config.xaiKey;
    _togetherKey.text = config.togetherKey;
  }

  @override
  void dispose() {
    _openAiKey.dispose();
    _claudeKey.dispose();
    _openRouterKey.dispose();
    _customBaseUrl.dispose();
    _customApiKey.dispose();
    _ollamaUrl.dispose();
    _geminiKey.dispose();
    _groqKey.dispose();
    _mistralKey.dispose();
    _deepseekKey.dispose();
    _xaiKey.dispose();
    _togetherKey.dispose();
    super.dispose();
  }

  Widget _presetKeyField(
    String label,
    TextEditingController controller,
    ValueChanged<String> onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$label API Key',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          obscureText: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
          onChanged: onChanged,
        ),
      ],
    );
  }

  Widget _presetModelDropdown(
    String currentModel,
    ValueChanged<String> onChanged,
  ) {
    return DropdownButtonFormField<String>(
      initialValue: _models.contains(currentModel)
          ? currentModel
          : (currentModel.isNotEmpty ? currentModel : null),
      items: [
        if (currentModel.isNotEmpty && !_models.contains(currentModel))
          DropdownMenuItem(value: currentModel, child: Text(currentModel)),
        ..._models.map(
          (m) => DropdownMenuItem(value: m, child: Text(m)),
        ),
      ],
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
      decoration: const InputDecoration(
        labelText: 'Model',
        border: OutlineInputBorder(),
      ),
    );
  }

  Widget _modelDropdown(String currentModel, ValueChanged<String> onChanged) {
    return DropdownButtonFormField<String>(
      initialValue: _models.contains(currentModel)
          ? currentModel
          : (currentModel.isNotEmpty ? currentModel : null),
      items: [
        if (currentModel.isNotEmpty && !_models.contains(currentModel))
          DropdownMenuItem(
            value: currentModel,
            child: Text(currentModel),
          ),
        ..._models.map(
          (m) => DropdownMenuItem(value: m, child: Text(m)),
        ),
      ],
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
      decoration: const InputDecoration(
        labelText: 'Model',
        border: OutlineInputBorder(),
      ),
    );
  }

  Future<void> _connectOpenRouter() async {
    final pair = generatePkcePair();
    final uri = Uri.parse(buildOpenRouterAuthUrl(pair.challenge));
    final launched = await ref.read(openRouterAuthLauncherProvider)(uri);
    if (!mounted) return;
    if (!launched) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open browser for OpenRouter sign-in'),
        ),
      );
      return;
    }
    final code = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final controller = TextEditingController();
        return AlertDialog(
          title: const Text('Connect OpenRouter'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Approve LemonTrack on the OpenRouter page that opened, '
                'then paste the authorization code shown there. '
                'Codes expire after 10 minutes.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  labelText: 'Authorization code',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: const Text('Connect'),
            ),
          ],
        );
      },
    );
    if (code == null || code.isEmpty || !mounted) return;
    try {
      final key = await ref.read(openRouterCodeExchangeProvider)(
        code: code,
        verifier: pair.verifier,
      );
      ref.read(aiEngineProvider.notifier).setOpenRouterKey(key);
      if (!mounted) return;
      setState(() => _openRouterKey.text = key);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('OpenRouter connected')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('OpenRouter connect failed: $e')),
      );
    }
  }

  Future<void> _fetchModels() async {
    setState(() => _loadingModels = true);
    final service = AIChatService(ref.read(aiEngineProvider));
    final models = await service.fetchModels();
    if (!mounted) return;
    setState(() {
      _models = models;
      _loadingModels = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(aiEngineProvider);
    final notifier = ref.read(aiEngineProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text('Provider', style: Theme.of(context).textTheme.titleMedium),
            const Spacer(),
            if (config.provider != AiProvider.claude &&
                config.provider != AiProvider.local)
              IconButton(
                tooltip: 'Refresh models',
                icon: _loadingModels
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh),
                onPressed: _loadingModels ? null : _fetchModels,
              ),
          ],
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<AiProvider>(
          initialValue: config.provider,
          items: const [
            DropdownMenuItem(value: AiProvider.openAi, child: Text('OpenAI')),
            DropdownMenuItem(value: AiProvider.claude, child: Text('Claude')),
            DropdownMenuItem(
              value: AiProvider.openRouter,
              child: Text('OpenRouter'),
            ),
            DropdownMenuItem(
              value: AiProvider.custom,
              child: Text('Custom (OpenAI-compatible)'),
            ),
            DropdownMenuItem(
              value: AiProvider.ollama,
              child: Text('Ollama (Local)'),
            ),
            DropdownMenuItem(
              value: AiProvider.local,
              child: Text('Local (on-device)'),
            ),
            DropdownMenuItem(value: AiProvider.gemini, child: Text('Gemini')),
            DropdownMenuItem(value: AiProvider.groq, child: Text('Groq')),
            DropdownMenuItem(value: AiProvider.mistral, child: Text('Mistral')),
            DropdownMenuItem(value: AiProvider.deepseek, child: Text('DeepSeek')),
            DropdownMenuItem(value: AiProvider.xai, child: Text('xAI')),
            DropdownMenuItem(value: AiProvider.together, child: Text('Together')),
          ],
          onChanged: (v) {
            if (v != null) {
              notifier.setProvider(v);
              setState(() => _models = []);
            }
          },
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        const SizedBox(height: 16),
        if (config.provider == AiProvider.openAi) ...[
          Text(
            'OpenAI API Key',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _openAiKey,
            obscureText: true,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            onChanged: notifier.setOpenAiKey,
          ),
          const SizedBox(height: 12),
          _modelDropdown(config.openAiModel, notifier.setOpenAiModel),
        ],
        if (config.provider == AiProvider.claude) ...[
          Text(
            'Claude API Key',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _claudeKey,
            obscureText: true,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            onChanged: notifier.setClaudeKey,
          ),
          const SizedBox(height: 12),
          TextField(
            decoration: const InputDecoration(
              labelText: 'Model',
              border: OutlineInputBorder(),
            ),
            controller: TextEditingController(text: config.claudeModel),
            onChanged: notifier.setClaudeModel,
          ),
        ],
        if (config.provider == AiProvider.openRouter) ...[
          Text(
            'OpenRouter API Key',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _openRouterKey,
            obscureText: true,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            onChanged: notifier.setOpenRouterKey,
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _connectOpenRouter,
            child: const Text('Connect with OpenRouter'),
          ),
          const SizedBox(height: 12),
          _modelDropdown(
            config.openRouterModel,
            notifier.setOpenRouterModel,
          ),
        ],
        if (config.provider == AiProvider.custom) ...[
          Text('Base URL', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          TextField(
            controller: _customBaseUrl,
            decoration: const InputDecoration(
              hintText: 'http://localhost:8080',
              border: OutlineInputBorder(),
            ),
            onChanged: notifier.setCustomBaseUrl,
          ),
          const SizedBox(height: 12),
          Text(
            'API Key (optional)',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _customApiKey,
            obscureText: true,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            onChanged: notifier.setCustomApiKey,
          ),
          const SizedBox(height: 12),
          _modelDropdown(config.customModel, notifier.setCustomModel),
        ],
        if (config.provider == AiProvider.ollama) ...[
          Text(
            'Ollama Base URL',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _ollamaUrl,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            onChanged: notifier.setOllamaBaseUrl,
          ),
          const SizedBox(height: 12),
          _modelDropdown(config.ollamaModel, notifier.setOllamaModel),
        ],
        if (config.provider == AiProvider.gemini) ...[
          _presetKeyField('Gemini', _geminiKey, notifier.setGeminiKey),
          const SizedBox(height: 12),
          _presetModelDropdown(config.geminiModel, notifier.setGeminiModel),
        ],
        if (config.provider == AiProvider.groq) ...[
          _presetKeyField('Groq', _groqKey, notifier.setGroqKey),
          const SizedBox(height: 12),
          _presetModelDropdown(config.groqModel, notifier.setGroqModel),
        ],
        if (config.provider == AiProvider.mistral) ...[
          _presetKeyField('Mistral', _mistralKey, notifier.setMistralKey),
          const SizedBox(height: 12),
          _presetModelDropdown(config.mistralModel, notifier.setMistralModel),
        ],
        if (config.provider == AiProvider.deepseek) ...[
          _presetKeyField('DeepSeek', _deepseekKey, notifier.setDeepseekKey),
          const SizedBox(height: 12),
          _presetModelDropdown(config.deepseekModel, notifier.setDeepseekModel),
        ],
        if (config.provider == AiProvider.xai) ...[
          _presetKeyField('xAI', _xaiKey, notifier.setXaiKey),
          const SizedBox(height: 12),
          _presetModelDropdown(config.xaiModel, notifier.setXaiModel),
        ],
        if (config.provider == AiProvider.together) ...[
          _presetKeyField('Together', _togetherKey, notifier.setTogetherKey),
          const SizedBox(height: 12),
          _presetModelDropdown(config.togetherModel, notifier.setTogetherModel),
        ],
      ],
    );
  }
}
