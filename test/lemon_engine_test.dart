import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/core/local_engine/lemon_engine.dart';

class FakeEngine extends GuardedLemonEngine {
  FakeEngine({this.failInit = false, this.hangGenerate = false});

  final bool failInit;
  final bool hangGenerate;
  StreamController<String>? hangController;
  String? loadedWith;

  @override
  Future<void> loadModel(String source) async {
    if (failInit) throw const EngineLoadException('init failed');
    loadedWith = source;
  }

  @override
  Stream<String> generateTokens(String prompt) {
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
    await first;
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
}
