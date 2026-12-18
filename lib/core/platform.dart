import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;

/// The few platform checks the app needs, in one place so platform-specific
/// extras (Android widgets, desktop tray) stay clearly isolated.
abstract final class AppPlatform {
  static bool get isAndroid => !kIsWeb && Platform.isAndroid;
  static bool get isWindows => !kIsWeb && Platform.isWindows;
  static bool get isLinux => !kIsWeb && Platform.isLinux;
  static bool get isDesktop => isWindows || isLinux;
}
