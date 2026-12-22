import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/core/local_engine/lemon_engine.dart';
import 'package:lemontrackai/core/local_engine/model_locator.dart';

void main() {
  test('hf source passes through unchanged', () async {
    const source =
        'hf://unsloth/SmolLM2-135M-Instruct-GGUF/SmolLM2-135M-Instruct-Q2_K.gguf';
    expect(await resolveModelSource(source), source);
  });

  test('missing file path throws EngineLoadException', () async {
    await expectLater(
      resolveModelSource('no/such/model.gguf'),
      throwsA(isA<EngineLoadException>()),
    );
  });

  test('existing file path returns unchanged', () async {
    final file = File('${Directory.systemTemp.path}/lemon_locator_test.gguf');
    await file.writeAsString('fake gguf');
    addTearDown(() async => file.exists().then((e) {
          if (e) file.delete();
        }));
    expect(await resolveModelSource(file.path), file.path);
  });
}
