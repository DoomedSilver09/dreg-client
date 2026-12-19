import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/session.dart';
import 'api/api_transport.dart';
import 'net_status.dart';

/// Data for a page: shown from the offline copy at once, then refreshed
/// from the server in the background. Without a copy it loads from the
/// server like a plain provider.
///
/// Gentle on the server: a copy younger than [freshFor] is not refreshed,
/// coming back online refreshes only what is on screen, and a page opened
/// again refreshes only if its data is older than [revisitAfter].
abstract class CachedNotifier<T> extends AsyncNotifier<T> {
  /// Loads the value through [t]: the server ([Session.transport]) or the
  /// offline copy. Must use only [t] for requests.
  Future<T> load(Session session, ApiTransport t);

  static const freshFor = Duration(minutes: 1);
  static const revisitAfter = Duration(minutes: 5);

  DateTime? _loadedAt;
  bool _inFlight = false;
  bool _watched = true;

  bool _olderThan(Duration d) =>
      _loadedAt == null || DateTime.now().difference(_loadedAt!) >= d;

  @override
  Future<T> build() async {
    final session = ref.watch(sessionProvider);
    if (session == null) throw StateError('Not signed in');
    final buildRef = ref;
    _watched = true;
    ref.onCancel(() => _watched = false);
    ref.onResume(() {
      _watched = true;
      if (_olderThan(revisitAfter)) unawaited(_quietRefresh(session, buildRef));
    });
    ref.listen(netStatusProvider.select((s) => s.offline), (was, offline) {
      if (was == true && !offline && _watched && _olderThan(freshFor)) {
        unawaited(_quietRefresh(session, buildRef));
      }
    });

    final copy = session.offlineCopy();
    if (copy != null) {
      try {
        final cached = await load(session, copy);
        _loadedAt = copy.oldest;
        if (_olderThan(freshFor)) unawaited(_quietRefresh(session, buildRef));
        return cached;
      } on NotCachedException {
        // Never loaded: ask the server.
      } on Object catch (e) {
        debugPrint('dreg: offline copy unusable ($runtimeType): $e');
      }
    }
    return _fromServer(session);
  }

  Future<T> _fromServer(Session session) async {
    _inFlight = true;
    try {
      final value = await load(session, session.transport);
      _loadedAt = DateTime.now();
      return value;
    } finally {
      _inFlight = false;
    }
  }

  Future<void> _quietRefresh(Session session, Ref buildRef) async {
    if (_inFlight) return;
    try {
      final fresh = await _fromServer(session);
      if (!buildRef.mounted) return;
      await future; // the offline copy is shown first
      if (!buildRef.mounted) return;
      state = AsyncData(fresh);
    } on Object {
      // Offline or server trouble: keep showing the offline copy; the
      // banner says so.
    }
  }

  /// Pull to refresh: loads from the server. If data is shown and loading
  /// fails, the data stays and the error is rethrown (for a snack bar).
  Future<void> refresh() async {
    final session = ref.read(sessionProvider);
    if (session == null) return;
    try {
      state = AsyncData(await _fromServer(session));
    } on Object catch (e, st) {
      if (state.hasValue) rethrow;
      state = AsyncError(e, st);
    }
  }

  /// A value that was loaded from the server anyway (by the sync).
  void setFresh(T value) {
    _loadedAt = DateTime.now();
    state = AsyncData(value);
  }
}
