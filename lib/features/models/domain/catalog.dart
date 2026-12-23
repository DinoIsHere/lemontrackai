import 'dart:convert';

/// Malformed catalog input. UI catches this and shows an empty catalog.
class CatalogException implements Exception {
  const CatalogException(this.message);

  final String message;

  @override
  String toString() => 'CatalogException: $message';
}

/// One downloadable model in the bundled catalog.
///
/// [sizeBytes] is approximate (catalog ships estimates, labeled as such).
class CatalogEntry {
  const CatalogEntry({
    required this.id,
    required this.name,
    required this.source,
    required this.sizeBytes,
    required this.paramsB,
    required this.quant,
    required this.minRamMb,
  });

  final String id;
  final String name;

  /// llamadart-loadable source, usually `hf://owner/repo/file.gguf`.
  final String source;
  final int sizeBytes;
  final double paramsB;
  final String quant;
  final int minRamMb;
}

/// Parses catalog JSON (`schemaVersion` 1). Unknown fields are ignored so
/// newer catalogs stay readable; missing required fields throw.
List<CatalogEntry> parseCatalog(String jsonString) {
  final dynamic decoded;
  try {
    decoded = jsonDecode(jsonString);
  } catch (_) {
    throw const CatalogException('Catalog is not valid JSON');
  }
  if (decoded is! Map<String, dynamic>) {
    throw const CatalogException('Catalog root must be an object');
  }
  final rawEntries = decoded['entries'];
  if (rawEntries is! List) {
    throw const CatalogException('Catalog is missing "entries"');
  }
  return rawEntries.map((raw) {
    if (raw is! Map<String, dynamic>) {
      throw const CatalogException('Catalog entry must be an object');
    }
    String reqString(String key) {
      final v = raw[key];
      if (v is! String || v.isEmpty) {
        throw CatalogException('Catalog entry missing "$key"');
      }
      return v;
    }

    int reqInt(String key) {
      final v = raw[key];
      if (v is! num) {
        throw CatalogException('Catalog entry missing numeric "$key"');
      }
      return v.toInt();
    }

    final params = raw['paramsB'];
    if (params is! num) {
      throw const CatalogException('Catalog entry missing numeric "paramsB"');
    }
    return CatalogEntry(
      id: reqString('id'),
      name: reqString('name'),
      source: reqString('source'),
      sizeBytes: reqInt('sizeBytes'),
      paramsB: params.toDouble(),
      quant: reqString('quant'),
      minRamMb: reqInt('minRamMb'),
    );
  }).toList();
}
