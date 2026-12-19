import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:path_provider/path_provider.dart';

import '../account_key.dart';
import '../preferences.dart';
import 'cache_db.dart';

/// The offline copy. `null` disables it (tests, unsupported platforms).
final cacheDbProvider = Provider<CacheDb?>((ref) {
  final db = CacheDb.open();
  ref.onDispose(db.close);
  // Answers nobody looked at for half a year (old calendar weeks …).
  unawaited(
    db
        .prune(DateTime.now().subtract(const Duration(days: 180)))
        .then<void>(
          (_) {},
          onError: (Object e) => debugPrint('dreg: prune failed: $e'),
        ),
  );
  return db;
});

/// Folder for downloaded attachments: the app's private cache folder, so
/// no storage permission is needed. Tests override it.
final attachmentsRootProvider = Provider<Future<Directory> Function()>(
  (ref) => () async {
    final base = await getApplicationCacheDirectory();
    return Directory('${base.path}${Platform.pathSeparator}attachments');
  },
);

/// The attachment folder of one account.
Future<Directory> attachmentsDir(
  Future<Directory> Function() root,
  String accountId,
) async {
  final base = await root();
  return Directory(
    '${base.path}${Platform.pathSeparator}${accountKey(accountId)}',
  );
}

/// Deletes everything kept offline for an account (answers + attachments).
/// Pass `ref.read` of a provider or widget ref.
Future<void> deleteOfflineData(
  T Function<T>(ProviderListenable<T>) read,
  String accountId,
) async {
  try {
    await read(cacheDbProvider)?.clearAccount(accountKey(accountId));
  } on Object catch (e) {
    debugPrint('dreg: could not clear the offline copy: ${e.runtimeType}');
  }
  try {
    // The next sync saves the pages again.
    await read(sharedPreferencesProvider).remove(offlineSavedKey(accountId));
  } on Object {
    // no preferences (tests)
  }
  try {
    final dir = await attachmentsDir(read(attachmentsRootProvider), accountId);
    if (await dir.exists()) await dir.delete(recursive: true);
  } on Object catch (e) {
    debugPrint('dreg: could not delete attachments: ${e.runtimeType}');
  }
}

/// When the sync last saved the extra pages for offline use (per account).
String offlineSavedKey(String accountId) =>
    'offline.savedAt.${accountKey(accountId)}';

/// "Delete saved data when signing out" (default on).
class DeleteOnSignOut extends Notifier<bool> {
  static const key = 'offline.deleteOnSignOut';

  @override
  bool build() => ref.watch(sharedPreferencesProvider).getBool(key) ?? true;

  Future<void> set(bool value) async {
    state = value;
    await ref.read(sharedPreferencesProvider).setBool(key, value);
  }
}

final deleteOnSignOutProvider = NotifierProvider<DeleteOnSignOut, bool>(
  DeleteOnSignOut.new,
);
