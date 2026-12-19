import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_transport.dart';
import '../../core/api/json.dart';
import '../../core/cached_notifier.dart';
import '../auth/session.dart';

class Profile {
  const Profile({
    this.name,
    this.username,
    this.email,
    this.role,
    this.emailNotifications,
  });

  final String? name;
  final String? username;
  final String? email;

  /// e.g. "Schüler/in".
  final String? role;

  /// Whether the school sends e-mails about new entries.
  final bool? emailNotifications;

  Profile copyWith({bool? emailNotifications}) => Profile(
    name: name,
    username: username,
    email: email,
    role: role,
    emailNotifications: emailNotifications ?? this.emailNotifications,
  );

  static Profile fromJson(Object? json) {
    final j = asMap(json) ?? const {};
    return Profile(
      name: asText(j['name']),
      username: asText(j['username']),
      email: asText(j['email']),
      role: asText(j['roleName']),
      emailNotifications: asBool(j['notificationsEnabled']),
    );
  }
}

/// docs/API.md → Profile. Changing the e-mail address is left to the
/// website (maintainer's decision); only the e-mail switch is written.
class ProfileApi {
  const ProfileApi(this._t);

  final ApiTransport _t;

  Future<Profile> load() async =>
      Profile.fromJson(await _t.post('api/profile/get'));

  Future<void> setEmailNotifications(bool enabled) async {
    final r = asMap(
      await _t.post('api/profile/updateNotificationSettings', {
        'notificationsEnabled': enabled,
      }),
    );
    if (r != null && asText(r['error']) != null) {
      throw ApiException(asText(r['message']) ?? asText(r['error'])!);
    }
  }
}

final profileProvider = AsyncNotifierProvider<ProfileController, Profile>(
  ProfileController.new,
);

class ProfileController extends CachedNotifier<Profile> {
  @override
  Future<Profile> load(Session session, ApiTransport t) => ProfileApi(t).load();

  /// Switches the school's e-mail notifications. Shown at once; undone and
  /// rethrown if the server refuses.
  Future<void> setEmailNotifications(bool enabled) async {
    final session = ref.read(sessionProvider);
    final before = state.value;
    if (session == null || before == null) return;
    state = AsyncData(before.copyWith(emailNotifications: enabled));
    try {
      await ProfileApi(session.transport).setEmailNotifications(enabled);
    } on Object {
      state = AsyncData(before);
      rethrow;
    }
  }
}
