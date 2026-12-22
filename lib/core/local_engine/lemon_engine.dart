import 'dart:async';

/// Error surfaced when a local model cannot be loaded.
class EngineLoadException implements Exception {
  const EngineLoadException(this.message);

  final String message;

  @override
  String toString() => 'EngineLoadException: $message';
}

/// Backend-agnostic interface for running a local model on-device.
///
/// Replies are collected in full by callers (no UI streaming); [generate]
/// is internal plumbing that yields token deltas.
abstract class LemonEngine {
  /// Loads [modelSource] (an `hf://` URI, a file path, or a resolved
  /// file path). Throws [EngineLoadException] on failure.
  Future<void> load(String modelSource);

  /// Generates reply tokens for [prompt]. Throws [StateError] when not
  /// loaded, already generating, or disposed.
  Stream<String> generate(String prompt);

  /// Stops the in-flight generation, if any.
  void stop();

  /// Frees all native resources. Safe to call exactly once effectively;
  /// further calls are no-ops.
  void dispose();

  bool get isReady;

  /// The source passed to the last successful [load], or null.
  String? get loadedSource;
}

/// [LemonEngine] with ready/busy/disposed guards shared by all backends.
///
/// Subclasses implement only [loadModel], [generateTokens], and
/// [disposeModel] (plus optional [stopModel]).
abstract class GuardedLemonEngine implements LemonEngine {
  bool _ready = false;
  bool _busy = false;
  bool _disposed = false;
  String? _loadedSource;

  StreamController<String>? _controller;
  StreamSubscription<String>? _subscription;

  @override
  bool get isReady => _ready && !_disposed;

  @override
  String? get loadedSource => _loadedSource;

  @override
  Future<void> load(String modelSource) async {
    if (_disposed) throw StateError('Engine has been disposed');
    try {
      await loadModel(modelSource);
    } on EngineLoadException {
      _ready = false;
      rethrow;
    } catch (e) {
      _ready = false;
      throw EngineLoadException(e.toString());
    }
    _ready = true;
    _loadedSource = modelSource;
  }

  @override
  Stream<String> generate(String prompt) {
    if (_disposed) throw StateError('Engine has been disposed');
    if (!_ready) throw StateError('Engine is not loaded');
    if (_busy) throw StateError('Engine is already generating');

    _busy = true;
    final controller = StreamController<String>();
    _controller = controller;
    _subscription = generateTokens(prompt).listen(
      controller.add,
      onError: (Object error, StackTrace stackTrace) {
        _busy = false;
        if (!controller.isClosed) {
          controller.addError(error, stackTrace);
          controller.close();
        }
      },
      onDone: () {
        _busy = false;
        if (!controller.isClosed) controller.close();
      },
    );
    return controller.stream;
  }

  @override
  void stop() {
    if (_disposed) return;
    stopModel();
    final sub = _subscription;
    _subscription = null;
    _busy = false;
    unawaited(sub?.cancel());
    final controller = _controller;
    _controller = null;
    if (controller != null && !controller.isClosed) controller.close();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _ready = false;
    final sub = _subscription;
    _subscription = null;
    _busy = false;
    unawaited(sub?.cancel());
    final controller = _controller;
    _controller = null;
    if (controller != null && !controller.isClosed) controller.close();
    disposeModel();
  }

  /// Backend load. Throw [EngineLoadException] with a readable message.
  Future<void> loadModel(String modelSource);

  /// Backend generation for an already-templated [prompt].
  Stream<String> generateTokens(String prompt);

  /// Backend teardown. Must tolerate being called once.
  void disposeModel();

  /// Optional backend stop hook (e.g. cancel in-flight decode).
  void stopModel() {}
}
