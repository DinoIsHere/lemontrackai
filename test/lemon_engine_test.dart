import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/core/local_engine/lemon_engine.dart';

class FakeEngine extends GuardedLemonEngine {
  FakeEngine({
    this.failInit = false,
    this.hangGenerate = false,
    this.loadGate,
  });

  bool failInit;
  final bool hangGenerate;
  final Completer<void>? loadGate;
  bool throwSyncOnGenerate = false;
  StreamController<String>? hangController;
  String? loadedWith;

  @override
  Future<void> loadModel(String source, LocalLoadProgress? onProgress) async {
    if (loadGate != null) await loadGate!.future;
    if (failInit) throw const EngineLoadException('init failed');
    loadedWith = source;
    onProgress?.call(50, 100);
  }

  @override
  Stream<String> generateTokens(String prompt) {
    if (throwSyncOnGenerate) throw StateError('backend boom');
    if (hangGenerate) {
      hangController = StreamController<String>();
      return hangController!.stream;
    }
    return Stream<String>.fromIterable(const ['Hello', ' world']);
  }

  @override
  void disposeModel() {}
}

void main() {
  test('load then generate emits tokens in order', () async {
    final engine = FakeEngine();
    await engine.load('model.gguf');
    expect(engine.isReady, isTrue);
    expect(engine.loadedSource, 'model.gguf');
    final tokens = await engine.generate('p').toList();
    expect(tokens, ['Hello', ' world']);
  });

  test('init failure surfaces error state', () async {
    final engine = FakeEngine(failInit: true);
    await expectLater(
      engine.load('nope.gguf'),
      throwsA(isA<EngineLoadException>()),
    );
    expect(engine.isReady, isFalse);
  });

  test('rejects concurrent generate', () async {
    final engine = FakeEngine(hangGenerate: true);
    await engine.load('model.gguf');
    final first = engine.generate('p').toList();
    expect(() => engine.generate('p2'), throwsA(isA<StateError>()));
    engine.stop();
    await expectLater(first, throwsA(isA<StateError>()));
    engine.dispose();
  });

  test('use after dispose throws', () async {
    final engine = FakeEngine();
    await engine.load('model.gguf');
    engine.dispose();
    expect(() => engine.generate('p'), throwsA(isA<StateError>()));
    await expectLater(engine.load('model.gguf'), throwsA(isA<StateError>()));
  });

  test('generate before load throws', () {
    final engine = FakeEngine();
    expect(() => engine.generate('p'), throwsA(isA<StateError>()));
  });

  test('load forwards download progress', () async {
    final engine = FakeEngine();
    final seen = <(int, int?)>[];
    await engine.load('model.gguf', onProgress: (r, t) => seen.add((r, t)));
    expect(seen, [(50, 100)]);
    engine.dispose();
  });

  test('load while generating throws and generation survives', () async {
    final engine = FakeEngine(hangGenerate: true);
    await engine.load('model.gguf');
    final pending = engine.generate('p').toList();
    await expectLater(
      engine.load('other.gguf'),
      throwsA(isA<StateError>()),
    );
    engine.stop();
    await expectLater(pending, throwsA(isA<StateError>()));
    expect(engine.isReady, isTrue);
    expect(engine.loadedSource, 'model.gguf');
    engine.dispose();
  });

  test('concurrent load throws', () async {
    final gate = Completer<void>();
    final engine = FakeEngine(loadGate: gate);
    final first = engine.load('a.gguf');
    await expectLater(engine.load('b.gguf'), throwsA(isA<StateError>()));
    gate.complete();
    await first;
    expect(engine.isReady, isTrue);
    expect(engine.loadedSource, 'a.gguf');
    engine.dispose();
  });

  test('sync backend throw does not wedge the engine', () async {
    final engine = FakeEngine()..throwSyncOnGenerate = true;
    await engine.load('model.gguf');
    expect(() => engine.generate('p'), throwsA(isA<StateError>()));
    engine.throwSyncOnGenerate = false;
    final tokens = await engine.generate('p').toList();
    expect(tokens, ['Hello', ' world']);
    engine.dispose();
  });

  test('token arriving after stop is dropped and stream errors', () async {
    final engine = FakeEngine(hangGenerate: true);
    await engine.load('model.gguf');
    final collected = <String>[];
    final done = Completer<void>();
    Object? error;
    void finish() {
      if (!done.isCompleted) done.complete();
    }

    engine.generate('p').listen(
      collected.add,
      onError: (Object e, StackTrace st) {
        error = e;
        finish();
      },
      onDone: finish,
    );
    engine.stop();
    engine.hangController!.add('late');
    await done.future;
    await pumpEventQueue();
    expect(collected, isEmpty);
    expect(error, isA<StateError>());
    engine.dispose();
  });

  test('failed reload keeps the previous model ready and usable', () async {
    final engine = FakeEngine();
    await engine.load('good.gguf');
    engine.failInit = true;
    await expectLater(
      engine.load('bogus.gguf'),
      throwsA(isA<EngineLoadException>()),
    );
    expect(engine.isReady, isTrue);
    expect(engine.loadedSource, 'good.gguf');
    final tokens = await engine.generate('p').toList();
    expect(tokens, ['Hello', ' world']);
    engine.dispose();
  });

  test('unload clears ready state and allows reload', () async {
    final engine = FakeEngine();
    await engine.load('model.gguf');
    await engine.unload();
    expect(engine.isReady, isFalse);
    expect(engine.loadedSource, isNull);
    expect(() => engine.generate('p'), throwsA(isA<StateError>()));
    await engine.load('model.gguf');
    expect(engine.isReady, isTrue);
    engine.dispose();
  });

  test('dispose during load fails the load and never becomes ready',
      () async {
    final gate = Completer<void>();
    final engine = FakeEngine(loadGate: gate);
    final loading = engine.load('model.gguf');
    engine.dispose();
    gate.complete();
    await expectLater(loading, throwsA(isA<StateError>()));
    expect(engine.isReady, isFalse);
  });

  test('stale generation done does not clear busy of newer generation',
      () async {
    final engine = FakeEngine(hangGenerate: true);
    await engine.load('model.gguf');
    final firstHang = engine.generate('p');
    final firstController = engine.hangController!;
    firstHang.listen((_) {}, onError: (_, _) {});
    engine.stop();
    final second = engine.generate('p2').toList();
    await firstController.close();
    await pumpEventQueue();
    expect(() => engine.generate('p3'), throwsA(isA<StateError>()));
    engine.stop();
    await expectLater(second, throwsA(isA<StateError>()));
    engine.dispose();
  });
}
