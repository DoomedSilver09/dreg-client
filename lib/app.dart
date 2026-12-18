import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme.dart';
import 'features/auth/session.dart';
import 'features/settings/settings.dart';
import 'l10n/app_localizations.dart';
import 'router.dart';

class DregApp extends ConsumerWidget {
  const DregApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final code = settings.languageCode;
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(amoled: settings.amoled),
      themeMode: settings.themeMode,
      locale: code == null ? null : Locale(code),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      localeListResolutionCallback: resolveLocale,
      routerConfig: ref.watch(routerProvider),
      // Any tap or scroll counts as activity for the session keep-alive.
      builder: (context, child) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => ref.read(sessionProvider.notifier).touch(),
        child: child,
      ),
    );
  }
}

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
