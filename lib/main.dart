import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/platform.dart';
import 'core/preferences.dart';
import 'core/riverpod.dart';
import 'features/desktop/desktop_shell.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(
    ProviderScope(
      retry: noAutomaticRetry,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        if (AppPlatform.isDesktop) ...[
          desktopShellProvider.overrideWithValue(NativeDesktopShell()),
          startHiddenProvider.overrideWithValue(
            args.contains(NativeDesktopShell.hiddenArg),
          ),
        ],
      ],
      child: const DregApp(),
    ),
  );
}
