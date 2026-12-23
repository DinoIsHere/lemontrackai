import 'dart:async';

/// Download progress during [LemonEngine.load]: bytes received so far and
/// total expected bytes when known. Backend-agnostic (no llamadart types).
typedef LocalLoadProgress = void Function(int receivedBytes, int? totalBytes);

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
  /// file path), reporting download progress when [onProgress] is given.
  /// Throws [EngineLoadException] on failure.
  Future<void> load(String modelSource, {LocalLoadProgress? onProgress});

  /// Unloads the current model (e.g. before deleting its file) without
  /// disposing the engine: a later [load] works again.
  Future<void> unload();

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
  bool _loading = false;
  bool _disposed = false;
  String? _loadedSource;

  StreamController<String>? _controller;
  StreamSubscription<String>? _subscription;

  @override
  bool get isReady => _ready && !_disposed;

  @override
  String? get loadedSource => _loadedSource;

  @override
  Future<void> load(String modelSource, {LocalLoadProgress? onProgress}) async {
    if (_disposed) throw StateError('Engine has been disposed');
    if (_busy) throw StateError('Engine is already generating');
    if (_loading) throw StateError('Engine is already loading a model');
    final hadPrevious = _ready && _loadedSource != null;
    _loading = true;
    _ready = false;
    try {
      await loadModel(modelSource, onProgress);
    } on EngineLoadException {
      // Backend contract: failed loads keep the previous model intact
      // (swap-after-success), so restore readiness instead of stranding it.
      if (hadPrevious) {
        _ready = true;
      } else {
        _loadedSource = null;
      }
      rethrow;
    } catch (e) {
      if (hadPrevious) {
        _ready = true;
      } else {
        _loadedSource = null;
      }
      throw EngineLoadException(e.toString());
    } finally {
      _loading = false;
    }
    if (_disposed) {
      // Disposed mid-load: free whatever the backend just loaded, then fail.
      disposeModel();
      throw StateError('Engine disposed during load');
    }
    _ready = true;
    _loadedSource = modelSource;
  }

  @override
  Future<void> unload() async {
    if (_disposed) throw StateError('Engine has been disposed');
    if (_loading) throw StateError('Engine is already loading a model');
    stop();
    _ready = false;
    _loadedSource = null;
    await disposeModelAsync();
  }

  @override
  Stream<String> generate(String prompt) {
    if (_disposed) throw StateError('Engine has been disposed');
    if (!_ready) throw StateError('Engine is not loaded');
    if (_busy) throw StateError('Engine is already generating');

    _busy = true;
    final controller = StreamController<String>();
    _controller = controller;
    try {
      _subscription = generateTokens(prompt).listen(
        (token) {
          if (!controller.isClosed) controller.add(token);
        },
        onError: (Object error, StackTrace stackTrace) {
          if (identical(_controller, controller)) {
            _busy = false;
            _subscription = null;
            _controller = null;
          }
          if (!controller.isClosed) {
            controller.addError(error, stackTrace);
            controller.close();
          }
        },
        onDone: () {
          if (identical(_controller, controller)) {
            _busy = false;
            _subscription = null;
            _controller = null;
          }
          if (!controller.isClosed) controller.close();
        },
      );
    } catch (_) {
      // Backend threw synchronously: never leave the engine wedged busy.
      _busy = false;
      _controller = null;
      _subscription = null;
      if (!controller.isClosed) controller.close();
      rethrow;
    }
    return controller.stream;
  }

  /// Errors the in-flight generation stream so callers never mistake a
  /// truncated reply for a complete one.
  void _interruptController() {
    final controller = _controller;
    _controller = null;
    if (controller != null && !controller.isClosed) {
      controller.addError(StateError('Generation interrupted'));
      controller.close();
    }
  }

  @override
  void stop() {
    if (_disposed) return;
    stopModel();
    final sub = _subscription;
    _subscription = null;
    _busy = false;
    unawaited(sub?.cancel());
    _interruptController();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _ready = false;
    try {
      stopModel();
    } catch (_) {
      // Best-effort native cancel during teardown.
    }
    final sub = _subscription;
    _subscription = null;
    _busy = false;
    unawaited(sub?.cancel());
    _interruptController();
    disposeModel();
  }

  /// Backend load. Throw [EngineLoadException] with a readable message.
  /// On failure the previously loaded model MUST remain intact
  /// (load-into-new, swap-after-success): the guard restores readiness.
  Future<void> loadModel(String modelSource, LocalLoadProgress? onProgress);

  /// Backend generation for an already-templated [prompt].
  Stream<String> generateTokens(String prompt);

  /// Backend teardown. Must tolerate being called once.
  void disposeModel();

  /// Async backend teardown for [unload] (must release file locks before
  /// returning). Defaults to the sync [disposeModel].
  Future<void> disposeModelAsync() async {
    disposeModel();
  }

  /// Optional backend stop hook (e.g. cancel in-flight decode).
  void stopModel() {}
}
