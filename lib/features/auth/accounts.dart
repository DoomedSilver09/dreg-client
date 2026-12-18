import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/api/json.dart';
import '../../core/school_host.dart';

/// Key-value storage for secrets. The app uses [SecureSecretStore]
/// (Keystore on Android, DPAPI on Windows, libsecret on Linux); tests use
/// [MemorySecretStore].
abstract interface class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureSecretStore implements SecretStore {
  SecureSecretStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class MemorySecretStore implements SecretStore {
  MemorySecretStore([Map<String, String>? initial]) : values = {...?initial};

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// One set of login data. The password is never part of this object.
class Account {
  const Account({
    required this.host,
    required this.username,
    this.displayName,
    this.savePassword = false,
  });

  /// School origin, e.g. `https://tfobz.digitalesregister.it`, or
  /// [SchoolHost.demo].
  final String host;
  final String username;

  /// Name shown in the account switcher (from the server after sign-in).
  final String? displayName;

  /// "Stay signed in": the password is kept in secure storage.
  final bool savePassword;

  static const demo = Account(host: SchoolHost.demo, username: 'demo');

  String get id =>
      '${Uri.encodeComponent(host)}|'
      '${Uri.encodeComponent(username.toLowerCase())}';

  bool get isDemo => SchoolHost.isDemo(host);

  String get label => displayName ?? username;

  Account copyWith({String? displayName, bool? savePassword}) => Account(
    host: host,
    username: username,
    displayName: displayName ?? this.displayName,
    savePassword: savePassword ?? this.savePassword,
  );

  Map<String, Object?> toJson() => {
    'host': host,
    'username': username,
    'displayName': displayName,
    'savePassword': savePassword,
  };

  static Account? fromJson(Object? json) {
    final m = asMap(json);
    final host = asText(m?['host']);
    final username = asText(m?['username']);
    if (host == null || username == null) return null;
    return Account(
      host: host,
      username: username,
      displayName: asText(m?['displayName']),
      savePassword: asBool(m?['savePassword']) ?? false,
    );
  }
}

/// Saved accounts and their passwords, all in secure storage (never in
/// shared preferences, the database or logs).
class AccountStore {
  AccountStore(this._secrets);

  final SecretStore _secrets;

  static const _kAccounts = 'accounts.v1';
  static const _kActive = 'accounts.active';
  static String _kPassword(String id) => 'password.$id';

  Future<List<Account>> load() async {
    final raw = await _secrets.read(_kAccounts);
    if (raw == null) return const [];
    try {
      return asList(jsonDecode(raw))
          .map(Account.fromJson)
          .whereType<Account>()
          .toList();
    } on FormatException {
      return const [];
    }
  }

  /// Adds or updates [account]. The password is stored only if the account
  /// says so; otherwise any stored password is removed.
  Future<List<Account>> save(Account account, {String? password}) async {
    final accounts = [
      for (final a in await load())
        if (a.id != account.id) a,
      account,
    ];
    await _secrets.write(
      _kAccounts,
      jsonEncode([for (final a in accounts) a.toJson()]),
    );
    if (account.savePassword && password != null) {
      await _secrets.write(_kPassword(account.id), password);
    } else if (!account.savePassword) {
      await _secrets.delete(_kPassword(account.id));
    }
    return accounts;
  }

  Future<String?> password(Account account) =>
      _secrets.read(_kPassword(account.id));

  /// Forgets the account and its password.
  Future<List<Account>> remove(Account account) async {
    final accounts = [
      for (final a in await load())
        if (a.id != account.id) a,
    ];
    await _secrets.write(
      _kAccounts,
      jsonEncode([for (final a in accounts) a.toJson()]),
    );
    await _secrets.delete(_kPassword(account.id));
    if (await activeId() == account.id) await setActive(null);
    return accounts;
  }

  Future<String?> activeId() => _secrets.read(_kActive);

  Future<void> setActive(String? id) =>
      id == null ? _secrets.delete(_kActive) : _secrets.write(_kActive, id);
}
