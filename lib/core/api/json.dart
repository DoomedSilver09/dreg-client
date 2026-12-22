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

/// `yyyy-MM-dd HH:mm:ss` (server local time) → local [DateTime]. Also
/// accepts `dd.MM.yyyy[ HH:mm[:ss]]` and Unix seconds/milliseconds.
DateTime? asDateTime(Object? v) {
  if (v is int && v > 100000000) {
    return DateTime.fromMillisecondsSinceEpoch(v < 100000000000 ? v * 1000 : v);
  }
  final s = asString(v)?.trim();
  if (s == null || s.isEmpty) return null;
  final iso = DateTime.tryParse(s.replaceFirst(' ', 'T'));
  if (iso != null) return iso;
  return _dottedDateTime.firstMatch(s) == null ? null : _dotted(s);
}

final _dottedDateTime = RegExp(
  r'(\d{1,2})\.(\d{1,2})\.(\d{4})(?:[ ,]+(\d{1,2}):(\d{2})(?::(\d{2}))?)?',
);

DateTime? _dotted(String s) {
  final m = _dottedDateTime.firstMatch(s);
  if (m == null) return null;
  int n(int i) => int.tryParse(m[i] ?? '') ?? 0;
  if (n(2) < 1 || n(2) > 12 || n(1) < 1 || n(1) > 31) return null;
  return DateTime(n(3), n(2), n(1), n(4), n(5), n(6));
}

final _entryKey = RegExp(
  r'creat|insert|entered|timestamp|time_stamp',
  caseSensitive: false,
);

/// When a teacher entered something. The known field is `createdTimeStamp`;
/// other spellings and a date inside the `created` text ("Lehrer,
/// 16.12.2026 14:05") are accepted too, in case the server differs.
/// Ignores `cancelled…` and `updated…` fields.
DateTime? entryTime(Map<String, Object?> j) {
  for (final k in const [
    'createdTimeStamp',
    'createdAt',
    'created_at',
    'insertTimeStamp',
    'enteredAt',
  ]) {
    if (asDateTime(j[k]) case final t?) return t;
  }
  for (final e in j.entries) {
    final k = e.key.toLowerCase();
    if (k.contains('cancel') || k.contains('update') || k == 'created') {
      continue;
    }
    if (_entryKey.hasMatch(k)) {
      if (asDateTime(e.value) case final t?) return t;
    }
  }
  final created = asString(j['created']);
  return created == null ? null : _dotted(created) ?? asDateTime(created);
}
