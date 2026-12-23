import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/local_engine/model_locator.dart';
import '../../../../features/models/data/model_store.dart';
import '../../../../features/models/domain/catalog.dart';
import '../../../../providers/ai_engine_provider.dart';
import '../../../../providers/local_engine_provider.dart';
import '../../../../providers/model_manager_provider.dart';

/// Local (on-device) model controls: source + installed selection, store
/// location, installed-model manager, engine settings, and the catalog
/// fetcher with download progress.
class LocalModelSection extends ConsumerStatefulWidget {
  const LocalModelSection({super.key});

  @override
  ConsumerState<LocalModelSection> createState() => _LocalModelSectionState();
}

class _LocalModelSectionState extends ConsumerState<LocalModelSection> {
  final _localModelSource = TextEditingController();
  final _storeDirController = TextEditingController();
  final _fetcherController = TextEditingController();
  bool _loadingLocal = false;
  String? _localStatus;
  bool _localStatusIsError = false;
  List<CatalogEntry> _catalog = [];
  String? _catalogError;
  bool _fetching = false;
  int _fetchReceived = 0;
  int? _fetchTotal;

  @override
  void initState() {
    super.initState();
    final config = ref.read(aiEngineProvider);
    _localModelSource.text = config.localModelSource;
    _storeDirController.text = config.localStoreDir;
    _loadCatalog();
  }

  @override
  void dispose() {
    _localModelSource.dispose();
    _storeDirController.dispose();
    _fetcherController.dispose();
    super.dispose();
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

  void _setStatus(String text, {bool isError = false}) {
    setState(() {
      _localStatus = text;
      _localStatusIsError = isError;
    });
  }

  Future<void> _loadLocalModel() async {
    // The text field is not persisted per keystroke: the typed source is
    // applied only after a successful load, so a typo can't strand the
    // previously working model.
    final source = _localModelSource.text.trim();
    if (source.isEmpty) {
      _setStatus('Enter a model source first', isError: true);
      return;
    }
    setState(() {
      _loadingLocal = true;
      _localStatus = null;
    });
    try {
      final engine = ref.read(localEngineProvider);
      final resolved = await resolveModelSource(source);
      await engine.load(resolved);
      ref.read(aiEngineProvider.notifier).setLocalModelSource(source);
      if (!mounted) return;
      _setStatus('Model loaded');
    } catch (e) {
      if (!mounted) return;
      _setStatus(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loadingLocal = false);
    }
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
    // Captured before awaits: config writes below must land even if this
    // section unmounts (provider switch) mid-fetch.
    final aiNotifier = ref.read(aiEngineProvider.notifier);
    final managerNotifier = ref.read(modelManagerProvider.notifier);
    setState(() {
      _fetching = true;
      _loadingLocal = true;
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
      aiNotifier.setLocalModelSource(source);
      await managerNotifier.refresh();
      if (!mounted) return;
      setState(() => _localModelSource.text = source);
      _setStatus('Model loaded');
    } catch (e) {
      if (!mounted) return;
      _setStatus(e.toString(), isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _fetching = false;
          _loadingLocal = false;
        });
      }
    }
  }

  Widget _installedDropdown(AiEngineConfig config) {
    final manager = ref.watch(modelManagerProvider);
    return manager.when(
      data: (models) {
        if (models.isEmpty) return const SizedBox.shrink();
        final paths = models.map((m) => m.path).toList();
        String? activePath;
        for (final p in paths) {
          if (sourceMatchesPath(config.localModelSource, p)) {
            activePath = p;
            break;
          }
        }
        return DropdownButtonFormField<String>(
          initialValue: activePath,
          items: models
              .map(
                (m) => DropdownMenuItem(
                  value: m.path,
                  child: Text('${m.name} (${_formatBytes(m.sizeBytes)})'),
                ),
              )
              .toList(),
          onChanged: (v) {
            if (v == null) return;
            ref.read(aiEngineProvider.notifier).setLocalModelSource(v);
            setState(() => _localModelSource.text = v);
          },
          decoration: const InputDecoration(
            labelText: 'Installed models',
            border: OutlineInputBorder(),
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (e, _) => Text('Could not list installed models: $e'),
    );
  }

  Widget _managerList(AiEngineConfig config) {
    final manager = ref.watch(modelManagerProvider);
    final notifier = ref.read(modelManagerProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'Installed models',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const Spacer(),
            IconButton(
              tooltip: 'Refresh',
              icon: const Icon(Icons.refresh),
              onPressed: notifier.refresh,
            ),
          ],
        ),
        manager.when(
          data: (models) {
            if (models.isEmpty) {
              return const Text('No models in the store yet.');
            }
            final total =
                models.fold<int>(0, (sum, m) => sum + m.sizeBytes);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final m in models)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${m.name} (${_formatBytes(m.sizeBytes)})'
                          '${sourceMatchesPath(config.localModelSource, m.path) ? ' • active' : ''}',
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          notifier.setActive(m.path);
                          setState(() => _localModelSource.text = m.path);
                        },
                        child: const Text('Use'),
                      ),
                      IconButton(
                        tooltip: 'Delete',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (dialogContext) => AlertDialog(
                              title: const Text('Delete model?'),
                              content: Text(
                                'Delete ${m.name} from the store? '
                                'This cannot be undone.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.of(dialogContext).pop(false),
                                  child: const Text('Cancel'),
                                ),
                                ElevatedButton(
                                  onPressed: () =>
                                      Navigator.of(dialogContext).pop(true),
                                  child: const Text('Delete'),
                                ),
                              ],
                            ),
                          );
                          if (confirmed != true || !mounted) return;
                          try {
                            await notifier.delete(m.path);
                          } catch (e) {
                            if (mounted) {
                              _setStatus('Delete failed: $e', isError: true);
                            }
                            return;
                          }
                          if (!mounted) return;
                          if (_localModelSource.text == m.path) {
                            setState(() => _localModelSource.clear());
                          }
                        },
                      ),
                    ],
                  ),
                Text('Total: ${_formatBytes(total)}'),
              ],
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Text('Could not list installed models: $e'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(aiEngineProvider);
    final notifier = ref.read(aiEngineProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Model source',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _localModelSource,
          decoration: const InputDecoration(
            hintText: 'hf://owner/repo/model.gguf or a .gguf file path',
            helperText: 'Applied when Load succeeds',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        _installedDropdown(config),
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
        Text('Model store', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Text(
          config.localStoreDir.isNotEmpty
              ? 'Store: ${config.localStoreDir}'
              : 'Store: <app documents>/models (default)',
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _storeDirController,
          decoration: const InputDecoration(
            labelText: 'Custom store directory (empty = default)',
            helperText: 'Absolute path — press Enter to apply',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (value) {
            final v = value.trim();
            if (v.isNotEmpty && !isAbsolutePath(v)) {
              _setStatus('Store path must be an absolute path',
                  isError: true);
              return;
            }
            notifier.setLocalStoreDir(v);
            ref.read(modelManagerProvider.notifier).refresh();
          },
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () {
            notifier.setLocalStoreDir('');
            setState(_storeDirController.clear);
            ref.read(modelManagerProvider.notifier).refresh();
          },
          child: const Text('Reset store to default'),
        ),
        const SizedBox(height: 16),
        _managerList(config),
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
        if (_catalogError != null) Text('Catalog unavailable: $_catalogError'),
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
    );
  }
}
