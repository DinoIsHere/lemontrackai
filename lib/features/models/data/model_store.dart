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

/// File-name identity between a configured model [source] and an installed
/// file [path]. Cached downloads are loaded by absolute path, but the
/// configured source is usually the `hf://`/URL it was fetched from — the
/// file name is the shared identity.
bool sourceMatchesPath(String source, String path) {
  if (source.isEmpty) return false;
  final s = source.replaceAll(r'\', '/');
  final p = path.replaceAll(r'\', '/');
  if (s == p) return true;
  if (s.split('/').last != p.split('/').last) return false;
  return s.startsWith('hf://') ||
      s.startsWith('http://') ||
      s.startsWith('https://') ||
      !s.contains('/');
}

/// True for rooted paths (`/…`, `\…`, `C:\…`, `C:/…`).
bool isAbsolutePath(String path) {
  final p = path.trim();
  if (p.isEmpty) return false;
  if (p.startsWith('/') || p.startsWith(r'\')) return true;
  return RegExp(r'^[A-Za-z]:[\\/]').hasMatch(p);
}

/// Total bytes of all installed models under [dir].
Future<int> storeTotalBytes(Directory dir) async {
  final models = await listInstalled(dir);
  return models.fold<int>(0, (sum, m) => sum + m.sizeBytes);
}
