/// Defensive JSON readers.
///
/// The server is not under our control and changes without notice. Every
/// reader returns null (or an empty collection) instead of throwing when a
/// field is missing or has an unexpected type, so a changed response shows
/// up as missing data rather than a crash.
library;

Map<String, Object?>? asMap(Object? v) =>
    v is Map ? v.map((k, e) => MapEntry('$k', e)) : null;

List<Object?> asList(Object? v) => v is List ? v : const [];

/// Iterates the maps inside a JSON list, skipping anything else.
Iterable<Map<String, Object?>> mapsIn(Object? v) =>
    asList(v).map(asMap).whereType<Map<String, Object?>>();

String? asString(Object? v) => switch (v) {
  String s => s,
  num n => '$n',
  _ => null,
};

/// Like [asString] but turns empty or blank strings into null.
String? asText(Object? v) {
  final s = asString(v)?.trim();
  return s == null || s.isEmpty ? null : s;
}

int? asInt(Object? v) => switch (v) {
  int i => i,
  double d => d.toInt(),
  String s => int.tryParse(s.trim()) ?? double.tryParse(s.trim())?.toInt(),
  bool b => b ? 1 : 0,
  _ => null,
};

double? asDouble(Object? v) => switch (v) {
  num n => n.toDouble(),
  String s => double.tryParse(s.trim().replaceAll(',', '.')),
  _ => null,
};

/// The server sends booleans as `true`, `1`, `"1"` or `"true"`.
bool? asBool(Object? v) => switch (v) {
  bool b => b,
  num n => n != 0,
  String s => switch (s.trim().toLowerCase()) {
    'true' || '1' => true,
    'false' || '0' || '' => false,
    _ => null,
  },
  _ => null,
};

/// `yyyy-MM-dd` (optionally followed by a time, which is ignored) → a local
/// date at midnight.
DateTime? asDate(Object? v) {
  final s = asString(v);
  if (s == null) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(s.trim());
  if (m == null) return null;
  return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
}

/// `yyyy-MM-dd HH:mm:ss` (server local time) → local [DateTime].
DateTime? asDateTime(Object? v) {
  final s = asString(v)?.trim();
  if (s == null || s.isEmpty) return null;
  return DateTime.tryParse(s.replaceFirst(' ', 'T'));
}
