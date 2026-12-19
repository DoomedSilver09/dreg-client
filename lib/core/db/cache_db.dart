import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

part 'cache_db.g.dart';

/// The last answer of the server to a read-only request, per account, so
/// every page can show something at once and work offline.
///
/// Never holds credentials: only the answers of the endpoints listed in
/// `cachedRequestKey` (no sign-in, no password calls).
class CachedResponses extends Table {
  /// `Account.id` (host + user name).
  TextColumn get account => text()();

  /// Path + request body (+ semester), see `cachedRequestKey`.
  TextColumn get requestKey => text()();

  /// The answer as JSON text.
  TextColumn get body => text()();

  DateTimeColumn get fetchedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {account, requestKey};
}

@DriftDatabase(tables: [CachedResponses])
class CacheDb extends _$CacheDb {
  CacheDb(super.e);

  /// The database file in the app's private support folder (not Documents,
  /// which users see on desktop).
  factory CacheDb.open() => CacheDb(
    driftDatabase(
      name: 'dreg_cache',
      native: const DriftNativeOptions(
        databaseDirectory: getApplicationSupportDirectory,
      ),
    ),
  );

  @override
  int get schemaVersion => 1;

  Future<CachedResponse?> read(String account, String key) =>
      (select(
            cachedResponses,
          )..where((r) => r.account.equals(account) & r.requestKey.equals(key)))
          .getSingleOrNull();

  Future<void> write(String account, String key, String body, DateTime at) =>
      into(cachedResponses).insertOnConflictUpdate(
        CachedResponsesCompanion.insert(
          account: account,
          requestKey: key,
          body: body,
          fetchedAt: at,
        ),
      );

  /// When anything was last loaded from the server for [account].
  Future<DateTime?> lastFetched(String account) {
    final newest = cachedResponses.fetchedAt.max();
    return (selectOnly(cachedResponses)
          ..addColumns([newest])
          ..where(cachedResponses.account.equals(account)))
        .map((row) => row.read(newest))
        .getSingle();
  }

  Future<void> clearAccount(String account) =>
      (delete(cachedResponses)..where((r) => r.account.equals(account))).go();

  /// Drops answers nobody asked for in a long time (old calendar weeks …).
  Future<void> prune(DateTime before) => (delete(
    cachedResponses,
  )..where((r) => r.fetchedAt.isSmallerThanValue(before))).go();
}

/// [CacheDb] bound to one account.
class ResponseStore {
  const ResponseStore(this.db, this.account);

  final CacheDb db;
  final String account;

  Future<CachedResponse?> read(String key) => db.read(account, key);

  Future<void> write(String key, String body, DateTime at) =>
      db.write(account, key, body, at);
}
