import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'lemon_engine.dart';

/// Resolves a configured model [source] to something the engine can load.
///
/// - `hf://…` sources pass through unchanged (llamadart downloads/caches).
/// - `assets/…` paths are extracted into the app documents directory
///   (an asset cannot be memory-mapped by llama.cpp in place).
/// - Anything else is treated as a file path and must exist.
Future<String> resolveModelSource(
  String source, {
  Directory? documentsDir,
}) async {
  if (source.startsWith('hf://') ||
      source.startsWith('https://') ||
      source.startsWith('http://')) {
    return source;
  }

  if (source.startsWith('assets/')) {
    final dir = documentsDir ?? await getApplicationDocumentsDirectory();
    final name = source.split('/').last;
    final target = File('${dir.path}/$name');
    // Bundled assets are immutable: if already extracted, never rewrite —
    // the engine may currently have this file open/mmap'd.
    if (await target.exists()) return target.path;
    try {
      final data = await rootBundle.load(source);
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      await target.writeAsBytes(bytes, flush: true);
    } catch (e) {
      throw EngineLoadException('Failed to extract asset model $source: $e');
    }
    return target.path;
  }

  if (await File(source).exists()) return source;
  throw EngineLoadException('Model file not found: $source');
}
