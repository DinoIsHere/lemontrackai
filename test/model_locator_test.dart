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

  test('http(s) URLs pass through unchanged', () async {
    const https = 'https://example.com/models/model.gguf';
    const http = 'http://localhost:8080/model.gguf';
    expect(await resolveModelSource(https), https);
    expect(await resolveModelSource(http), http);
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

  testWidgets('asset already extracted is not overwritten', (tester) async {
    // Real IO + rootBundle need the real async zone inside testWidgets.
    final result = await tester.runAsync(
      () async {
        final dir = await Directory.systemTemp.createTemp('lemon_locator_');
        try {
          final target = File('${dir.path}/README.md');
          await target.writeAsString('sentinel');
          final resolved = await resolveModelSource(
            'assets/models/README.md',
            documentsDir: dir,
          );
          final content = await target.readAsString();
          return (resolved, content, target.path);
        } finally {
          await dir.delete(recursive: true);
        }
      },
    );
    expect(result, isNotNull);
    expect(result!.$1, result.$3);
    expect(result.$2, 'sentinel');
  });
}
