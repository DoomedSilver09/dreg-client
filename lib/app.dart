import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/preferences.dart';
import 'core/theme.dart';
import 'features/auth/session.dart';
import 'features/desktop/desktop_host.dart';
import 'features/home_widgets/home_widgets.dart';
import 'features/lock/app_lock.dart';
import 'features/settings/settings.dart';
import 'l10n/app_localizations.dart';
import 'router.dart';

class DregApp extends ConsumerWidget {
  const DregApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final code = settings.languageCode;
    // Signing out (or switching account): the home-screen widgets stop
    // showing the old account's timetable and homework.
    ref.listen(
      sessionProvider.select(
        (s) => s == null || s.isDemo ? null : s.account.id,
      ),
      (previous, next) {
        if (previous == null || previous == next) return;
        final prefs = ref.read(sharedPreferencesProvider);
        unawaited(
          clearHomeWidgets(
            sink: ref.read(homeWidgetsProvider),
            prefs: prefs,
            accountId: previous,
            l10n: appLocalizations(prefs),
          ),
        );
      },
    );
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(
        settings.resolvedDesign,
        settings.accent == null ? null : Color(settings.accent!),
      ),
      darkTheme: AppTheme.dark(
        amoled: settings.amoled,
        design: settings.resolvedDesign,
        accent: settings.accent == null ? null : Color(settings.accent!),
      ),
      themeMode: settings.themeMode,
      locale: code == null ? null : Locale(code),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      localeListResolutionCallback: resolveLocale,
      routerConfig: ref.watch(routerProvider),
      // Any tap or scroll counts as activity for the session keep-alive.
      builder: (context, child) => DesktopHost(
        child: LockGate(
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) => ref.read(sessionProvider.notifier).touch(),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// The app's language outside the widget tree (notifications, home-screen
/// widgets, the background task). The open app passes the binding's
/// [system] locales; the background task has no binding.
AppLocalizations currentLocalizations(
  SharedPreferences prefs, {
  List<Locale>? system,
}) {
  final code = prefs.getString('settings.language');
  return lookupAppLocalizations(
    code != null
        ? Locale(code)
        : resolveLocale(
            system ?? PlatformDispatcher.instance.locales,
            AppLocalizations.supportedLocales,
          ),
  );
}

/// [currentLocalizations] from inside the running app.
AppLocalizations appLocalizations(SharedPreferences prefs) =>
    currentLocalizations(
      prefs,
      system: WidgetsBinding.instance.platformDispatcher.locales,
    );

/// System language if we have it, otherwise German (the school's main
/// language and the app's default).
Locale resolveLocale(List<Locale>? preferred, Iterable<Locale> supported) {
  for (final p in preferred ?? const <Locale>[]) {
    for (final s in supported) {
      if (s.languageCode == p.languageCode) return s;
    }
  }
  return const Locale('de');
}
