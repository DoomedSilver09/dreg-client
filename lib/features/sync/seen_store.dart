import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/account_key.dart';

import 'whats_new.dart';

/// Remembers which items the app has already seen, per account, to decide
/// what is new: opaque keys (ids, dates) and when each was first seen.
/// Separately it keeps a [history] of what was new (short text, subject,
/// times) so the news page can show it after it leaves the server's lists;
/// both are deleted on sign-out.
///
/// A source (grades, dashboard, server notifications) seen for the first
/// time is a *baseline*: its items are recorded without being reported, so
/// the first sync does not announce everything that already exists.
class SeenStore {
  SeenStore(this._prefs, String accountId) : _id = accountKey(accountId);

  final SharedPreferences _prefs;
  final String _id;

  /// Oldest entries are dropped beyond this.
  static const maxEntries = 3000;

  /// About a school year of news.
  static const maxHistory = 1500;

  String get _kSeen => 'sync.seen.$_id';
  String get _kSources => 'sync.sources.$_id';
  String get _kHistory => 'sync.history.$_id';

  /// Everything that was new, oldest first, with when the app noticed it.
  List<({NewsItem item, DateTime noticed})> history() {
    final raw = _prefs.getString(_kHistory);
    if (raw == null) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return [for (final e in list) ?_fromJson(e)];
    } on FormatException {
      return const [];
    }
  }

  static ({NewsItem item, DateTime noticed})? _fromJson(Object? e) {
    if (e is! Map) return null;
    final key = e['k'];
    final text = e['t'];
    final seen = e['s'];
    if (key is! String || !key.contains(':') || text is! String) return null;
    if (seen is! int) return null;
    DateTime? time(Object? v) =>
        v is int ? DateTime.fromMillisecondsSinceEpoch(v) : null;
    return (
      item: NewsItem(
        key: key,
        kind: NewsKind.values.asNameMap()[e['kind']] ?? NewsKind.other,
        text: text,
        subject: e['sub'] is String ? e['sub'] as String : null,
        detail: e['d'] is String ? e['d'] as String : null,
        enteredAt: time(e['e']),
        due: time(e['due']),
        route: e['r'] is String ? e['r'] as String : '/notifications',
      ),
      noticed: DateTime.fromMillisecondsSinceEpoch(seen),
    );
  }

  Future<void> _remember(List<NewsItem> fresh, DateTime now) async {
    if (fresh.isEmpty) return;
    final raw = _prefs.getString(_kHistory);
    var list = <Object?>[];
    try {
      final old = raw == null ? null : jsonDecode(raw);
      if (old is List) list = old;
    } on FormatException {
      // Start over.
    }
    list.addAll([
      for (final i in fresh)
        {
          'k': i.key,
          'kind': i.kind.name,
          't': i.text,
          'sub': ?i.subject,
          'd': ?i.detail,
          'e': ?i.enteredAt?.millisecondsSinceEpoch,
          'due': ?i.due?.millisecondsSinceEpoch,
          'r': i.route,
          's': now.millisecondsSinceEpoch,
        },
    ]);
    if (list.length > maxHistory) list = list.sublist(list.length - maxHistory);
    await _prefs.setString(_kHistory, jsonEncode(list));
  }

  Map<String, int> _load() {
    final raw = _prefs.getString(_kSeen);
    if (raw == null) return {};
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return {};
      return {
        for (final e in m.entries)
          if (e.value is int) '${e.key}': e.value as int,
      };
    } on FormatException {
      return {};
    }
  }

  Set<String> _sources() => {...?_prefs.getStringList(_kSources)};

  bool contains(String key) => _load().containsKey(key);

  String get _kReminded => 'sync.reminded.$_id';

  /// True the first time [key] is asked for (reminders are sent once).
  Future<bool> markOnce(String key) async {
    final done = _prefs.getStringList(_kReminded) ?? const [];
    if (done.contains(key)) return false;
    final next = [...done, key];
    await _prefs.setStringList(
      _kReminded,
      next.length > 100 ? next.sublist(next.length - 100) : next,
    );
    return true;
  }

  /// When each item was first seen; null for items that already existed at
  /// the baseline (their real age is unknown).
  Map<String, DateTime?> firstSeen() => {
    for (final e in _load().entries)
      e.key: e.value == 0 ? null : DateTime.fromMillisecondsSinceEpoch(e.value),
  };

  /// Records [current] and returns the items not seen before. Items of a
  /// source in [checked] that is new to this store are recorded silently.
  Future<List<NewsItem>> update(
    List<NewsItem> current, {
    required Set<String> checked,
    required DateTime now,
  }) async {
    final seen = _load();
    final known = _sources();
    final fresh = <NewsItem>[];
    for (final item in current) {
      if (!checked.contains(item.source) || seen.containsKey(item.key)) {
        continue;
      }
      if (known.contains(item.source)) {
        seen[item.key] = now.millisecondsSinceEpoch;
        fresh.add(item);
      } else {
        seen[item.key] = 0;
      }
    }
    if (seen.length > maxEntries) {
      final sorted = seen.entries.toList()
        ..sort((a, b) => a.value.compareTo(b.value));
      for (final e in sorted.take(seen.length - maxEntries)) {
        seen.remove(e.key);
      }
    }
    await _prefs.setString(_kSeen, jsonEncode(seen));
    await _prefs.setStringList(_kSources, {...known, ...checked}.toList());
    await _remember(fresh, now);
    return fresh;
  }

  /// On sign-out.
  Future<void> clear() async {
    await _prefs.remove(_kSeen);
    await _prefs.remove(_kSources);
    await _prefs.remove(_kHistory);
  }
}
