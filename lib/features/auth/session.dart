import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_transport.dart';
import '../../core/api/fixture_transport.dart';
import '../../core/api/user_config.dart';
import '../../core/school_host.dart';

/// One set of login data. Passwords are never part of this object.
class Account {
  const Account({required this.host, required this.username});

  /// School origin, e.g. `https://tfobz.digitalesregister.it`, or
  /// [SchoolHost.demo].
  final String host;
  final String username;

  bool get isDemo => SchoolHost.isDemo(host);
}

/// A signed-in account together with what the server told us about the user.
class Session {
  const Session({
    required this.account,
    required this.config,
    required this.transport,
  });

  final Account account;
  final UserConfig config;

  /// How requests for this session reach the server (or the demo fixtures).
  final ApiTransport transport;

  bool get isDemo => account.isDemo;
}

/// Loads a demo fixture from the app bundle. Tests override this.
final fixtureLoaderProvider = Provider<FixtureLoader>(
  (ref) =>
      (name) => rootBundle.loadString('test/fixtures/$name'),
);

/// The current session, or null when nobody is signed in.
class SessionController extends Notifier<Session?> {
  @override
  Session? build() => null;

  /// Signs in to the built-in demo school (no network access at all).
  Future<void> startDemo() async {
    final transport = FixtureTransport(ref.read(fixtureLoaderProvider));
    final config = UserConfig.fromHomeHtml(await transport.getText(''));
    if (config == null) {
      throw const ApiException('Demo config is missing');
    }
    state = Session(
      account: const Account(host: SchoolHost.demo, username: 'demo'),
      config: config,
      transport: transport,
    );
  }

  void signOut() => state = null;
}

final sessionProvider = NotifierProvider<SessionController, Session?>(
  SessionController.new,
);
