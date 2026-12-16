class ToolArgumentException implements Exception {
  ToolArgumentException(this.message);
  final String message;
  @override
  String toString() => message;
}

String? optionalString(Map<String, dynamic> args, String key) {
  final value = args[key];
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

String requireString(Map<String, dynamic> args, String key) {
  final value = optionalString(args, key);
  if (value == null) throw ToolArgumentException('$key is required');
  return value;
}

DateTime requireDate(Map<String, dynamic> args, String key) {
  final value = optionalString(args, key);
  if (value == null) throw ToolArgumentException('$key is required (ISO-8601)');
  final parsed = DateTime.tryParse(value);
  if (parsed == null) {
    throw ToolArgumentException('$key must be ISO-8601, got "$value"');
  }
  return parsed;
}

DateTime? optionalDate(Map<String, dynamic> args, String key) =>
    optionalString(args, key) == null ? null : requireDate(args, key);

bool optionalBool(Map<String, dynamic> args, String key) => args[key] == true;

T enumByName<T extends Enum>(List<T> values, String? name, T fallback) {
  for (final value in values) {
    if (value.name == name) return value;
  }
  return fallback;
}

String dateKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
