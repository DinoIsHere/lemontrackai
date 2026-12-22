import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/local_engine/model_locator.dart';
import '../../../features/models/domain/catalog.dart';
import '../../../providers/model_manager_provider.dart';
import '../data/openrouter_oauth.dart';
import '../../../features/chat/data/ai_chat_service.dart';
import '../../../providers/ai_engine_provider.dart';
import '../../../providers/local_engine_provider.dart';

class AiEngineScreen extends ConsumerStatefulWidget {
  const AiEngineScreen({super.key});

  @override
  ConsumerState<AiEngineScreen> createState() => _AiEngineScreenState();
}

class _AiEngineScreenState extends ConsumerState<AiEngineScreen> {
  final _openAiKey = TextEditingController();
  final _claudeKey = TextEditingController();
  final _openRouterKey = TextEditingController();
  final _customBaseUrl = TextEditingController();
  final _customApiKey = TextEditingController();
  final _ollamaUrl = TextEditingController();
  final _localModelSource = TextEditingController();
  final _geminiKey = TextEditingController();
  final _groqKey = TextEditingController();
  final _mistralKey = TextEditingController();
  final _deepseekKey = TextEditingController();
  final _xaiKey = TextEditingController();
  final _togetherKey = TextEditingController();
  List<String> _models = [];
  bool _loadingModels = false;
  bool _loadingLocal = false;
  String? _localStatus;
  bool _localStatusIsError = false;
  final _fetcherController = TextEditingController();
  List<CatalogEntry> _catalog = [];
  String? _catalogError;
  bool _fetching = false;
  int _fetchReceived = 0;
  int? _fetchTotal;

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
    _localModelSource.text = config.localModelSource;
    _geminiKey.text = config.geminiKey;
    _groqKey.text = config.groqKey;
    _mistralKey.text = config.mistralKey;
    _deepseekKey.text = config.deepseekKey;
    _xaiKey.text = config.xaiKey;
    _togetherKey.text = config.togetherKey;
    _loadCatalog();
  }

  Future<void> _loadCatalog() async {
    try {
      final raw = await rootBundle.loadString('assets/catalog/models.json');
      final entries = parseCatalog(raw);
      if (!mounted) return;
      setState(() => _catalog = entries);
    } catch (e) {
      if (!mounted) return;
      setState(() => _catalogError = e.toString());
    }
  }

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  Future<void> _fetchModel(String source, {String? sizeLabel}) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Download model'),
        content: Text(
          'Source: $source\n'
          'Size: ${sizeLabel ?? 'unknown'}\n\n'
          'Downloads can be large — a Wi-Fi connection is recommended.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Download'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _fetching = true;
      _fetchReceived = 0;
      _fetchTotal = null;
      _localStatus = null;
    });
    try {
      final engine = ref.read(localEngineProvider);
      final resolved = await resolveModelSource(source);
      await engine.load(
        resolved,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _fetchReceived = received;
            _fetchTotal = total;
          });
        },
      );
      ref.read(aiEngineProvider.notifier).setLocalModelSource(source);
      if (!mounted) return;
      setState(() {
        _localStatus = 'Model loaded';
        _localStatusIsError = false;
      });
      await ref.read(modelManagerProvider.notifier).refresh();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _localStatus = e.toString();
        _localStatusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  @override
  void dispose() {
    _openAiKey.dispose();
    _claudeKey.dispose();
    _openRouterKey.dispose();
    _customBaseUrl.dispose();
    _customApiKey.dispose();
    _ollamaUrl.dispose();
    _localModelSource.dispose();
    _geminiKey.dispose();
    _groqKey.dispose();
    _mistralKey.dispose();
    _deepseekKey.dispose();
    _xaiKey.dispose();
    _togetherKey.dispose();
    _fetcherController.dispose();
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

  Future<void> _loadLocalModel() async {
    setState(() {
      _loadingLocal = true;
      _localStatus = null;
    });
    try {
      final engine = ref.read(localEngineProvider);
      final resolved = await resolveModelSource(
        ref.read(aiEngineProvider).localModelSource,
      );
      await engine.load(resolved);
      if (!mounted) return;
      setState(() {
        _localStatus = 'Model loaded';
        _localStatusIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _localStatus = e.toString();
        _localStatusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _loadingLocal = false);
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Engine'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          if (config.provider != AiProvider.claude &&
              config.provider != AiProvider.local)
            IconButton(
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
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Provider', style: Theme.of(context).textTheme.titleMedium),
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
            DropdownButtonFormField<String>(
              initialValue: _models.contains(config.openAiModel)
                  ? config.openAiModel
                  : (config.openAiModel.isNotEmpty ? config.openAiModel : null),
              items: [
                if (config.openAiModel.isNotEmpty &&
                    !_models.contains(config.openAiModel))
                  DropdownMenuItem(
                    value: config.openAiModel,
                    child: Text(config.openAiModel),
                  ),
                ..._models.map(
                  (m) => DropdownMenuItem(value: m, child: Text(m)),
                ),
              ],
              onChanged: (v) {
                if (v != null) notifier.setOpenAiModel(v);
              },
              decoration: const InputDecoration(
                labelText: 'Model',
                border: OutlineInputBorder(),
              ),
            ),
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
            DropdownButtonFormField<String>(
              initialValue: _models.contains(config.openRouterModel)
                  ? config.openRouterModel
                  : (config.openRouterModel.isNotEmpty
                        ? config.openRouterModel
                        : null),
              items: [
                if (config.openRouterModel.isNotEmpty &&
                    !_models.contains(config.openRouterModel))
                  DropdownMenuItem(
                    value: config.openRouterModel,
                    child: Text(config.openRouterModel),
                  ),
                ..._models.map(
                  (m) => DropdownMenuItem(value: m, child: Text(m)),
                ),
              ],
              onChanged: (v) {
                if (v != null) notifier.setOpenRouterModel(v);
              },
              decoration: const InputDecoration(
                labelText: 'Model',
                border: OutlineInputBorder(),
              ),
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
            DropdownButtonFormField<String>(
              initialValue: _models.contains(config.customModel)
                  ? config.customModel
                  : (config.customModel.isNotEmpty ? config.customModel : null),
              items: [
                if (config.customModel.isNotEmpty &&
                    !_models.contains(config.customModel))
                  DropdownMenuItem(
                    value: config.customModel,
                    child: Text(config.customModel),
                  ),
                ..._models.map(
                  (m) => DropdownMenuItem(value: m, child: Text(m)),
                ),
              ],
              onChanged: (v) {
                if (v != null) notifier.setCustomModel(v);
              },
              decoration: const InputDecoration(
                labelText: 'Model',
                border: OutlineInputBorder(),
              ),
            ),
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
            DropdownButtonFormField<String>(
              initialValue: _models.contains(config.ollamaModel)
                  ? config.ollamaModel
                  : (config.ollamaModel.isNotEmpty ? config.ollamaModel : null),
              items: [
                if (config.ollamaModel.isNotEmpty &&
                    !_models.contains(config.ollamaModel))
                  DropdownMenuItem(
                    value: config.ollamaModel,
                    child: Text(config.ollamaModel),
                  ),
                ..._models.map(
                  (m) => DropdownMenuItem(value: m, child: Text(m)),
                ),
              ],
              onChanged: (v) {
                if (v != null) notifier.setOllamaModel(v);
              },
              decoration: const InputDecoration(
                labelText: 'Model',
                border: OutlineInputBorder(),
              ),
            ),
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
          if (config.provider == AiProvider.local) ...[
            Text(
              'Model source',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _localModelSource,
              decoration: const InputDecoration(
                hintText: 'hf://owner/repo/model.gguf or a .gguf file path',
                border: OutlineInputBorder(),
              ),
              onChanged: notifier.setLocalModelSource,
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _loadingLocal ? null : _loadLocalModel,
              child: _loadingLocal
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Load model'),
            ),
            if (_localStatus != null) ...[
              const SizedBox(height: 8),
              Text(
                _localStatus!,
                style: TextStyle(
                  color: _localStatusIsError
                      ? Theme.of(context).colorScheme.error
                      : null,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              'Model settings',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              initialValue: config.localContextSize,
              items: const [
                DropdownMenuItem(value: 2048, child: Text('Context 2048')),
                DropdownMenuItem(value: 4096, child: Text('Context 4096')),
                DropdownMenuItem(value: 8192, child: Text('Context 8192')),
                DropdownMenuItem(value: 16384, child: Text('Context 16384')),
              ],
              onChanged: (v) {
                if (v != null) notifier.setLocalContextSize(v);
              },
              decoration: const InputDecoration(
                labelText: 'Context size',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: config.localThreads,
              items: const [
                DropdownMenuItem(value: 0, child: Text('Auto')),
                DropdownMenuItem(value: 2, child: Text('2 threads')),
                DropdownMenuItem(value: 4, child: Text('4 threads')),
                DropdownMenuItem(value: 6, child: Text('6 threads')),
                DropdownMenuItem(value: 8, child: Text('8 threads')),
              ],
              onChanged: (v) {
                if (v != null) notifier.setLocalThreads(v);
              },
              decoration: const InputDecoration(
                labelText: 'Threads',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: config.localMaxTokens,
              items: const [
                DropdownMenuItem(value: 256, child: Text('256 tokens')),
                DropdownMenuItem(value: 512, child: Text('512 tokens')),
                DropdownMenuItem(value: 1024, child: Text('1024 tokens')),
                DropdownMenuItem(value: 2048, child: Text('2048 tokens')),
                DropdownMenuItem(value: 4096, child: Text('4096 tokens')),
              ],
              onChanged: (v) {
                if (v != null) notifier.setLocalMaxTokens(v);
              },
              decoration: const InputDecoration(
                labelText: 'Max reply tokens',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Text('Temperature: ${config.localTemperature.toStringAsFixed(1)}'),
            Slider(
              value: config.localTemperature.clamp(0, 2).toDouble(),
              min: 0,
              max: 2,
              divisions: 20,
              label: config.localTemperature.toStringAsFixed(1),
              onChanged: notifier.setLocalTemperature,
            ),
            const SizedBox(height: 16),
            Text(
              'Get a model',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (_catalogError != null)
              Text('Catalog unavailable: $_catalogError'),
            for (final entry in _catalog)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${entry.name} (~${_formatBytes(entry.sizeBytes)}, ${entry.quant})',
                    ),
                  ),
                  TextButton(
                    onPressed: _fetching
                        ? null
                        : () => _fetchModel(
                              entry.source,
                              sizeLabel: '~${_formatBytes(entry.sizeBytes)}',
                            ),
                    child: const Text('Fetch'),
                  ),
                ],
              ),
            const SizedBox(height: 8),
            TextField(
              controller: _fetcherController,
              decoration: const InputDecoration(
                labelText: 'Custom source',
                hintText: 'hf://owner/repo/model.gguf or https://…/model.gguf',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: _fetching
                  ? null
                  : () {
                      final source = _fetcherController.text.trim();
                      if (source.isNotEmpty) _fetchModel(source);
                    },
              child: const Text('Fetch model'),
            ),
            if (_fetching) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: (_fetchTotal != null && _fetchTotal! > 0)
                    ? _fetchReceived / _fetchTotal!
                    : null,
              ),
              const SizedBox(height: 4),
              Text(
                '${_formatBytes(_fetchReceived)}'
                '${_fetchTotal != null ? ' / ${_formatBytes(_fetchTotal!)}' : ''}',
              ),
            ],
          ],
        ],
      ),
    );
  }
}
