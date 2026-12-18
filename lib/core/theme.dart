import 'package:material_ui/material_ui.dart';

/// Material 3 themes for the app, generated from one seed colour.
abstract final class AppTheme {
  static const seed = Color(0xFF1565C0);

  /// Width of the navigation drawer (modal and permanent).
  static const drawerWidth = 304.0;

  /// Horizontal padding the navigation drawer puts around each destination.
  static const drawerTilePadding = 12.0;

  static ThemeData light() => _build(ColorScheme.fromSeed(seedColor: seed));

  /// [amoled] turns all background surfaces pure black (saves power on
  /// OLED screens) while keeping cards and sheets slightly lifted.
  static ThemeData dark({bool amoled = false}) {
    var scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.dark,
    );
    if (amoled) {
      scheme = scheme.copyWith(
        surface: Colors.black,
        surfaceContainerLowest: Colors.black,
        surfaceContainerLow: const Color(0xFF0B0B0D),
        surfaceContainer: const Color(0xFF111114),
        surfaceContainerHigh: const Color(0xFF18181B),
        surfaceContainerHighest: const Color(0xFF202024),
      );
    }
    return _build(scheme);
  }

  static ThemeData _build(ColorScheme scheme) => ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    visualDensity: VisualDensity.adaptivePlatformDensity,
    drawerTheme: const DrawerThemeData(width: drawerWidth),
    navigationDrawerTheme: const NavigationDrawerThemeData(
      indicatorSize: Size(drawerWidth - 2 * drawerTilePadding, 56),
    ),
  );
}
