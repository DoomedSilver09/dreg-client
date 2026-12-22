import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../db/cache_db.dart';
import 'api_transport.dart';

/// Read-only endpoints whose answers are kept for offline use.
const _cachedPaths = {
  'api/student/dashboard/dashboard',
  'api/student/all_subjects',
  'api/student/subject_detail',
  'api/calendar/student',
  'api/student/dashboard/absences',
  'api/message/getMyMessages',
  'api/notification/unread',
  'api/profile/get',
};

/// Grade answers depend on the semester chosen with `?semesterWechsel=`
/// (server-side state), so it is part of their key.
const _perSemester = {'api/student/all_subjects', 'api/student/subject_detail'};

final _semesterSwitch = RegExp(r'^\?semesterWechsel=(\d)$');

/// The cache key of a request, or null if its answer is not kept.
@visibleForTesting
String? cachedRequestKey(
  String path,
  Map<String, Object?> body,
  int? semester,
) {
  if (!_cachedPaths.contains(path)) return null;
  final sorted = Map.fromEntries(
    body.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
  );
  final s = _perSemester.contains(path) ? ' @s${semester ?? 0}' : '';
  return '$path ${jsonEncode(sorted)}$s';
}

/// Passes requests to the server and keeps the answers of read-only
/// endpoints in the [store]. Reports whether the server was reachable.
class CachingTransport implements ApiTransport {
  CachingTransport(
    this.inner, {
    required this.store,
    this.onReachable,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final ApiTransport inner;
  final ResponseStore store;

  /// `true` after an answer, `false` when the server could not be reached.
  final void Function(bool reachable, DateTime at)? onReachable;

  final DateTime Function() _clock;
  int? _semester;

  Future<T> _track<T>(Future<T> Function() request) async {
    try {
      final result = await request();
      onReachable?.call(true, _clock());
      return result;
    } on NetworkException {
      onReachable?.call(false, _clock());
      rethrow;
    }
  }

  @override
  Future<Object?> post(
    String path, [
    Map<String, Object?> body = const {},
  ]) async {
    final key = cachedRequestKey(path, body, _semester);
    final result = await _track(() => inner.post(path, body));
    if (key != null) {
      try {
        await store.write(key, jsonEncode(result), _clock());
      } on Object catch (e) {
        // A full disk must not break the app; it just works less offline.
        debugPrint('dreg: could not keep $path offline: ${e.runtimeType}');
      }
    }
    return result;
  }

  @override
  Future<String> postText(
    String path, [
    Map<String, Object?> body = const {},
  ]) async {
    final result = await _track(() => inner.postText(path, body));
    if (_semesterSwitch.firstMatch(path) case final m?) {
      _semester = int.parse(m[1]!);
    }
    return result;
  }

  @override
  Future<String> getText(String path) => _track(() => inner.getText(path));

  @override
  Future<Object?> postDirect(String path, Map<String, Object?> body) =>
      _track(() => inner.postDirect(path, body));

  @override
  Future<String> getTextDirect(String path) =>
      _track(() => inner.getTextDirect(path));

  @override
  Future<Uint8List> download(String path, Map<String, Object?> query) =>
      _track(() => inner.download(path, query));

  @override
  Future<Object?> upload(
    String path, {
    required Uint8List bytes,
    required String fileName,
    Map<String, String> fields = const {},
  }) => _track(
    () => inner.upload(path, bytes: bytes, fileName: fileName, fields: fields),
  );

  @override
  void clearSession() => inner.clearSession();
}

/// Answers read-only requests from the offline copy only; everything else
/// throws [NotCachedException]. Used to show a page at once, before (or
/// instead of) asking the server.
class OfflineCopy implements ApiTransport {
  OfflineCopy(this.store);

  final ResponseStore store;
  int? _semester;

  /// When the oldest answer used so far was loaded from the server.
  DateTime? oldest;

  @override
  Future<Object?> post(
    String path, [
    Map<String, Object?> body = const {},
  ]) async {
    final key = cachedRequestKey(path, body, _semester);
    final row = key == null ? null : await store.read(key);
    if (row == null) throw NotCachedException(path: path);
    final at = row.fetchedAt;
    if (oldest == null || at.isBefore(oldest!)) oldest = at;
    return jsonDecode(row.body);
  }

  @override
  Future<String> postText(
    String path, [
    Map<String, Object?> body = const {},
  ]) async {
    if (_semesterSwitch.firstMatch(path) case final m?) {
      _semester = int.parse(m[1]!);
      return '';
    }
    throw NotCachedException(path: path);
  }

  @override
  Future<String> getText(String path) async =>
      throw NotCachedException(path: path);

  @override
  Future<Object?> postDirect(String path, Map<String, Object?> body) async =>
      throw NotCachedException(path: path);

  @override
  Future<String> getTextDirect(String path) async =>
      throw NotCachedException(path: path);

  @override
  Future<Uint8List> download(String path, Map<String, Object?> query) async =>
      throw NotCachedException(path: path);

  @override
  Future<Object?> upload(
    String path, {
    required Uint8List bytes,
    required String fileName,
    Map<String, String> fields = const {},
  }) async => throw NotCachedException(path: path);

  @override
  void clearSession() {}
}
