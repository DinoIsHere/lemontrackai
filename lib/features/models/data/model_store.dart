import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// One GGUF file found in the model store.
class InstalledModel {
  const InstalledModel({
    required this.name,
    required this.path,
    required this.sizeBytes,
  });

  final String name;
  final String path;
  final int sizeBytes;
}

/// Resolves the model store directory: [override] when non-empty, else
/// `<documents>/models`. Created on demand. [documentsBase] is injectable
/// for tests.
Future<Directory> resolveStoreDir(
  String override, {
  Directory? documentsBase,
}) async {
  final trimmed = override.trim();
  final dir = trimmed.isNotEmpty
      ? Directory(trimmed)
      : Directory(
          '${(documentsBase ?? await getApplicationDocumentsDirectory()).path}'
          '${Platform.pathSeparator}models',
        );
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir;
}

/// Recursively lists `*.gguf` files under [dir], sorted by file name.
Future<List<InstalledModel>> listInstalled(Directory dir) async {
  if (!await dir.exists()) return [];
  final models = <InstalledModel>[];
  await for (final entity in dir.list(recursive: true, followLinks: false)) {
    if (entity is File && entity.path.toLowerCase().endsWith('.gguf')) {
      models.add(
        InstalledModel(
          name: entity.path.replaceAll(r'\', '/').split('/').last,
          path: entity.path,
          sizeBytes: await entity.length(),
        ),
      );
    }
  }
  models.sort((a, b) => a.name.compareTo(b.name));
  return models;
}

/// Deletes one installed model file.
Future<void> deleteInstalled(String path) async {
  final file = File(path);
  if (!await file.exists()) {
    throw StateError('Model not found: $path');
  }
  await file.delete();
}

/// Total bytes of all installed models under [dir].
Future<int> storeTotalBytes(Directory dir) async {
  final models = await listInstalled(dir);
  return models.fold<int>(0, (sum, m) => sum + m.sizeBytes);
}
