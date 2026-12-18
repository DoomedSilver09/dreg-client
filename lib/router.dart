import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'features/auth/login_page.dart';
import 'features/auth/session.dart';
import 'features/auth/welcome_page.dart';
import 'features/settings/settings_page.dart';
import 'features/shell/app_shell.dart';
import 'features/shell/destinations.dart';

abstract final class Routes {
  static const welcome = '/welcome';
  static const login = '/login';
  static const settings = '/settings';
  static const dashboard = '/dashboard';

  /// Reachable without being signed in.
  static const public = {welcome, login, settings};
}

final routerProvider = Provider<GoRouter>((ref) {
  // Re-run the redirect whenever someone signs in or out.
  final sessionChanged = ValueNotifier(0);
  ref.listen(sessionProvider, (_, _) => sessionChanged.value++);

  final router = GoRouter(
    initialLocation: Routes.dashboard,
    refreshListenable: sessionChanged,
    redirect: (context, state) {
      final signedIn = ref.read(sessionProvider) != null;
      final location = state.matchedLocation;
      if (!signedIn && !Routes.public.contains(location)) return Routes.welcome;
      if (signedIn &&
          (location == Routes.welcome || location == Routes.login)) {
        return Routes.dashboard;
      }
      return null;
    },
    routes: [
      GoRoute(path: Routes.welcome, builder: (_, _) => const WelcomePage()),
      GoRoute(path: Routes.login, builder: (_, _) => const LoginPage()),
      GoRoute(path: Routes.settings, builder: (_, _) => const SettingsPage()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(navigationShell: shell),
        branches: [
          for (final d in appDestinations)
            StatefulShellBranch(
              routes: [GoRoute(path: d.path, builder: (_, _) => d.page)],
            ),
        ],
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    sessionChanged.dispose();
  });
  return router;
});
