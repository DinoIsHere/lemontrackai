import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/models/domain/catalog.dart';

void main() {
  test('parses valid catalog with exact field values', () {
    final json = jsonEncode({
      'schemaVersion': 1,
      'entries': [
        {
          'id': 'smollm2-135m-q2k',
          'name': 'SmolLM2 135M Q2_K',
          'source':
              'hf://unsloth/SmolLM2-135M-Instruct-GGUF/SmolLM2-135M-Instruct-Q2_K.gguf',
          'sizeBytes': 88201792,
          'paramsB': 0.135,
          'quant': 'Q2_K',
          'minRamMb': 512,
        },
      ],
    });
    final entries = parseCatalog(json);
    expect(entries.length, 1);
    expect(entries.first.id, 'smollm2-135m-q2k');
    expect(entries.first.sizeBytes, 88201792);
    expect(entries.first.paramsB, 0.135);
    expect(entries.first.minRamMb, 512);
  });

  test('unknown extra fields are ignored', () {
    final json = jsonEncode({
      'schemaVersion': 1,
      'futureField': true,
      'entries': [
        {
          'id': 'x',
          'name': 'X',
          'source': 'hf://a/b/c.gguf',
          'sizeBytes': 10,
          'paramsB': 1.0,
          'quant': 'Q4_K_M',
          'minRamMb': 100,
          'tokPerSec': 42,
        },
      ],
    });
    expect(parseCatalog(json).single.id, 'x');
  });

  test('missing required field throws CatalogException', () {
    final json = jsonEncode({
      'schemaVersion': 1,
      'entries': [
        {'id': 'x', 'name': 'X'},
      ],
    });
    expect(() => parseCatalog(json), throwsA(isA<CatalogException>()));
  });

  test('malformed JSON throws CatalogException', () {
    expect(() => parseCatalog('not json'), throwsA(isA<CatalogException>()));
    expect(() => parseCatalog('{"schemaVersion":1}'),
        throwsA(isA<CatalogException>()));
  });
}
