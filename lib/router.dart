import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'features/messages/compose_page.dart';
import 'features/messages/message_page.dart';
import 'features/auth/login_page.dart';
import 'features/auth/session.dart';
import 'features/auth/unsupported_page.dart';
import 'features/auth/welcome_page.dart';
import 'features/grades/subject_page.dart';
import 'features/calculator/subject_calculator_page.dart';
import 'features/settings/settings_page.dart';
import 'features/shell/app_shell.dart';
import 'features/shell/destinations.dart';

abstract final class Routes {
  static const splash = '/splash';
  static const welcome = '/welcome';
  static const login = '/login';
  static const settings = '/settings';
  static const dashboard = '/dashboard';
  static const unsupported = '/unsupported';

  /// Reachable without being signed in.
  static const public = {welcome, login, settings};
}

/// Where to go for [location], given the app state. Pure, for tests.
@visibleForTesting
String? redirectFor({
  required String location,
  required bool starting,
  required Session? session,
  required bool hasLastAccount,
  bool adding = false,
}) {
  if (starting) return location == Routes.splash ? null : Routes.splash;
  final signedOut = hasLastAccount ? Routes.login : Routes.welcome;
  if (session == null) {
    return Routes.public.contains(location) ? null : signedOut;
  }
  if (session.isTeacher) {
    const allowed = {Routes.unsupported, Routes.settings};
    return allowed.contains(location) ? null : Routes.unsupported;
  }
  if (location == Routes.login && adding) return null;
  const notWhenSignedIn = {
    Routes.splash,
    Routes.welcome,
    Routes.login,
    Routes.unsupported,
  };
  return notWhenSignedIn.contains(location) ? Routes.dashboard : null;
}

final routerProvider = Provider<GoRouter>((ref) {
  // Re-run the redirect when startup finishes and on sign-in / sign-out.
  final changed = ValueNotifier(0);
  ref.listen(startupProvider, (_, _) => changed.value++);
  ref.listen(sessionProvider, (_, _) => changed.value++);

  final router = GoRouter(
    initialLocation: Routes.splash,
    refreshListenable: changed,
    redirect: (context, state) => redirectFor(
      location: state.matchedLocation,
      starting: ref.read(startupProvider).isLoading,
      session: ref.read(sessionProvider),
      hasLastAccount: ref.read(sessionProvider.notifier).lastAccount != null,
      adding: state.uri.queryParameters['add'] == '1',
    ),
    routes: [
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashPage()),
      GoRoute(path: Routes.welcome, builder: (_, _) => const WelcomePage()),
      GoRoute(
        path: Routes.login,
        builder: (_, state) => LoginPage(
          adding: state.uri.queryParameters['add'] == '1',
          account: state.extra is Account ? state.extra! as Account : null,
        ),
      ),
      GoRoute(path: Routes.settings, builder: (_, _) => const SettingsPage()),
      GoRoute(
        path: Routes.unsupported,
        builder: (_, _) => const UnsupportedRolePage(),
      ),
      GoRoute(
        path: '/messages/new',
        builder: (_, state) => ComposePage(
          replyTo: int.tryParse(state.uri.queryParameters['reply'] ?? ''),
          forward: int.tryParse(state.uri.queryParameters['forward'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/messages/message/:id',
        builder: (_, state) => MessagePage(
          messageId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
        ),
      ),
      GoRoute(
        path: '/grades/subject/:id/calculator',
        builder: (_, state) => SubjectCalculatorPage(
          subjectId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
          semester:
              int.tryParse(state.uri.queryParameters['semester'] ?? '') ?? 1,
          name: state.uri.queryParameters['name'],
        ),
      ),
      GoRoute(
        path: '/grades/subject/:id',
        builder: (_, state) => SubjectPage(
          subjectId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
          semester:
              int.tryParse(state.uri.queryParameters['semester'] ?? '') ?? 1,
          name: state.uri.queryParameters['name'],
        ),
      ),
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
    changed.dispose();
  });
  return router;
});
