import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lemontrackai/features/models/data/model_store.dart';

void main() {
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('lemon_store_');
  });

  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  Future<File> writeFile(String rel, int bytes) async {
    final file = File('${tmp.path}/$rel');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(List<int>.filled(bytes, 7));
    return file;
  }

  test('resolveStoreDir uses override path and creates it', () async {
    final target = Directory('${tmp.path}/custom-store');
    final resolved = await resolveStoreDir(target.path);
    expect(resolved.path, target.path);
    expect(await target.exists(), isTrue);
  });

  test('resolveStoreDir defaults to <base>/models', () async {
    final resolved = await resolveStoreDir('', documentsBase: tmp);
    expect(resolved.path, '${tmp.path}${Platform.pathSeparator}models');
    expect(await resolved.exists(), isTrue);
  });

  test('listInstalled finds nested gguf files with sizes, ignores others',
      () async {
    final dir = await resolveStoreDir('', documentsBase: tmp);
    await writeFile('models/a.gguf', 100);
    await writeFile('models/sub/b.GGUF', 250);
    await writeFile('models/notes.txt', 10);
    await File('${dir.path}/c.gguf').writeAsBytes(List<int>.filled(40, 1));

    final models = await listInstalled(dir);
    expect(models.map((m) => m.name), ['a.gguf', 'b.GGUF', 'c.gguf']);
    expect(models[0].sizeBytes, 100);
    expect(models[1].sizeBytes, 250);
    expect(models[2].sizeBytes, 40);
    expect(await storeTotalBytes(dir), 390);
  });

  test('listInstalled on missing dir returns empty', () async {
    expect(await listInstalled(Directory('${tmp.path}/nope')), isEmpty);
  });

  test('sourceMatchesPath matches hf/http sources by file name', () {
    expect(
      sourceMatchesPath(
        'hf://unsloth/X-GGUF/model-x.gguf',
        '/store/model-x.gguf',
      ),
      isTrue,
    );
    expect(
      sourceMatchesPath(
        'https://example.com/a/model-x.gguf',
        r'C:\store\model-x.gguf',
      ),
      isTrue,
    );
    expect(sourceMatchesPath('/store/model-x.gguf', '/store/model-x.gguf'),
        isTrue);
    expect(sourceMatchesPath('model-x.gguf', '/store/model-x.gguf'), isTrue);
    expect(
      sourceMatchesPath('hf://unsloth/X-GGUF/other.gguf', '/store/model-x.gguf'),
      isFalse,
    );
    expect(sourceMatchesPath('', '/store/model-x.gguf'), isFalse);
    expect(
      sourceMatchesPath('/elsewhere/model-x.gguf', '/store/model-x.gguf'),
      isFalse,
    );
  });

  test('isAbsolutePath accepts only rooted paths', () {
    expect(isAbsolutePath('/data/models'), isTrue);
    expect(isAbsolutePath(r'\data\models'), isTrue);
    expect(isAbsolutePath(r'C:\models'), isTrue);
    expect(isAbsolutePath('C:/models'), isTrue);
    expect(isAbsolutePath('relative/path'), isFalse);
    expect(isAbsolutePath('models'), isFalse);
    expect(isAbsolutePath(''), isFalse);
    expect(isAbsolutePath('   '), isFalse);
  });

  test('deleteInstalled removes file; missing file throws StateError',
      () async {
    final file = await writeFile('gone.gguf', 5);
    await deleteInstalled(file.path);
    expect(await file.exists(), isFalse);
    await expectLater(
      deleteInstalled(file.path),
      throwsA(isA<StateError>()),
    );
  });
}
