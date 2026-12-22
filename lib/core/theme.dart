import 'package:material_ui/material_ui.dart';

/// The app's looks: the Jordan river (phones) and the city of Zion
/// (desktop), plus the plain Material look.
enum AppDesign { jordan, zion, classic }

/// Tells painted decorations (see `DesignArt`) which design is active.
class DesignDecor extends ThemeExtension<DesignDecor> {
  const DesignDecor(this.design);

  final AppDesign design;

  static AppDesign of(BuildContext context) =>
      Theme.of(context).extension<DesignDecor>()?.design ?? AppDesign.classic;

  @override
  DesignDecor copyWith({AppDesign? design}) =>
      DesignDecor(design ?? this.design);

  @override
  DesignDecor lerp(DesignDecor? other, double t) =>
      t < 0.5 ? this : (other ?? this);
}

/// Material 3 themes for the app.
abstract final class AppTheme {
  static const seed = Color(0xFF1565C0);

  /// Width of the navigation drawer (modal and permanent).
  static const drawerWidth = 304.0;

  /// Horizontal padding the navigation drawer puts around each destination.
  static const drawerTilePadding = 12.0;

  /// Corner radius of cards and sheets in the designed looks.
  static const radius = 20.0;

  static ThemeData light([
    AppDesign design = AppDesign.classic,
    Color? accent,
  ]) => _build(_accented(_scheme(design, Brightness.light), accent), design);

  /// The user's accent replaces the primary colours, the design keeps its
  /// surfaces and art.
  static ColorScheme _accented(ColorScheme s, Color? accent) {
    if (accent == null) return s;
    final a = ColorScheme.fromSeed(seedColor: accent, brightness: s.brightness);
    return s.copyWith(
      primary: a.primary,
      onPrimary: a.onPrimary,
      primaryContainer: a.primaryContainer,
      onPrimaryContainer: a.onPrimaryContainer,
      inversePrimary: a.inversePrimary,
      surfaceTint: a.surfaceTint,
    );
  }

  /// [amoled] turns all background surfaces pure black (saves power on
  /// OLED screens) while keeping cards and sheets slightly lifted.
  static ThemeData dark({
    bool amoled = false,
    AppDesign design = AppDesign.classic,
    Color? accent,
  }) {
    var scheme = _accented(_scheme(design, Brightness.dark), accent);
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
    return _build(scheme, design);
  }

  static ColorScheme _scheme(AppDesign design, Brightness b) {
    final light = b == Brightness.light;
    return switch (design) {
      AppDesign.classic => ColorScheme.fromSeed(seedColor: seed, brightness: b),
      // River teal, reeds, clay and the sand of the banks.
      AppDesign.jordan =>
        light
            ? ColorScheme.fromSeed(
                seedColor: const Color(0xFF0E7C86),
                primary: const Color(0xFF0B6E79),
                onPrimary: Colors.white,
                primaryContainer: const Color(0xFFB8ECEE),
                onPrimaryContainer: const Color(0xFF00363C),
                secondary: const Color(0xFF5C7A2E),
                secondaryContainer: const Color(0xFFDDEBC0),
                onSecondaryContainer: const Color(0xFF1B2A00),
                tertiary: const Color(0xFFB5652B),
                tertiaryContainer: const Color(0xFFFFDCC4),
                onTertiaryContainer: const Color(0xFF3A1800),
                surface: const Color(0xFFFBF7EF),
                surfaceContainerLowest: Colors.white,
                surfaceContainerLow: const Color(0xFFF6F0E3),
                surfaceContainer: const Color(0xFFF1E9D9),
                surfaceContainerHigh: const Color(0xFFEBE2CF),
                surfaceContainerHighest: const Color(0xFFE5DBC6),
                onSurface: const Color(0xFF1F1B14),
                onSurfaceVariant: const Color(0xFF4E4639),
                outline: const Color(0xFF7F7667),
                outlineVariant: const Color(0xFFD3C8B4),
              )
            : ColorScheme.fromSeed(
                seedColor: const Color(0xFF0E7C86),
                brightness: b,
                primary: const Color(0xFF7FD6DC),
                onPrimary: const Color(0xFF003539),
                primaryContainer: const Color(0xFF0B4F57),
                onPrimaryContainer: const Color(0xFFB8ECEE),
                secondary: const Color(0xFFB9D48A),
                secondaryContainer: const Color(0xFF3A4F16),
                onSecondaryContainer: const Color(0xFFDDEBC0),
                tertiary: const Color(0xFFF4B98A),
                tertiaryContainer: const Color(0xFF6E3A10),
                onTertiaryContainer: const Color(0xFFFFDCC4),
                surface: const Color(0xFF0D1A1E),
                surfaceContainerLowest: const Color(0xFF081114),
                surfaceContainerLow: const Color(0xFF11222A),
                surfaceContainer: const Color(0xFF15282F),
                surfaceContainerHigh: const Color(0xFF1B3038),
                surfaceContainerHighest: const Color(0xFF223A43),
                onSurface: const Color(0xFFE2EBEC),
                onSurfaceVariant: const Color(0xFFBCC9CB),
                outline: const Color(0xFF87979A),
                outlineVariant: const Color(0xFF3B4B4F),
              ),
      // Jerusalem stone, gold, olive trees and the sky over the city.
      AppDesign.zion =>
        light
            ? ColorScheme.fromSeed(
                seedColor: const Color(0xFF8C6A1C),
                primary: const Color(0xFF8C6A1C),
                onPrimary: Colors.white,
                primaryContainer: const Color(0xFFF5E1A8),
                onPrimaryContainer: const Color(0xFF2C1F00),
                secondary: const Color(0xFF5B6930),
                secondaryContainer: const Color(0xFFDFE7B5),
                onSecondaryContainer: const Color(0xFF1A2000),
                tertiary: const Color(0xFF2F5E8E),
                tertiaryContainer: const Color(0xFFD3E4FF),
                onTertiaryContainer: const Color(0xFF001C38),
                surface: const Color(0xFFFAF6EC),
                surfaceContainerLowest: Colors.white,
                surfaceContainerLow: const Color(0xFFF4EEE0),
                surfaceContainer: const Color(0xFFEEE6D4),
                surfaceContainerHigh: const Color(0xFFE8DFCA),
                surfaceContainerHighest: const Color(0xFFE2D8C1),
                onSurface: const Color(0xFF1E1B13),
                onSurfaceVariant: const Color(0xFF4D4636),
                outline: const Color(0xFF7E7664),
                outlineVariant: const Color(0xFFD2C6AE),
              )
            : ColorScheme.fromSeed(
                seedColor: const Color(0xFF8C6A1C),
                brightness: b,
                primary: const Color(0xFFE7C46A),
                onPrimary: const Color(0xFF3E2E00),
                primaryContainer: const Color(0xFF5A4300),
                onPrimaryContainer: const Color(0xFFF5E1A8),
                secondary: const Color(0xFFC2CF8C),
                secondaryContainer: const Color(0xFF434F1B),
                onSecondaryContainer: const Color(0xFFDFE7B5),
                tertiary: const Color(0xFFA3C9FF),
                tertiaryContainer: const Color(0xFF0F4472),
                onTertiaryContainer: const Color(0xFFD3E4FF),
                surface: const Color(0xFF12151D),
                surfaceContainerLowest: const Color(0xFF0B0D13),
                surfaceContainerLow: const Color(0xFF171B24),
                surfaceContainer: const Color(0xFF1C212B),
                surfaceContainerHigh: const Color(0xFF232833),
                surfaceContainerHighest: const Color(0xFF2B313D),
                onSurface: const Color(0xFFE8E2D6),
                onSurfaceVariant: const Color(0xFFCBC4B4),
                outline: const Color(0xFF958F80),
                outlineVariant: const Color(0xFF4A4639),
              ),
    };
  }

  static ThemeData _build(ColorScheme scheme, AppDesign design) {
    final base = ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      visualDensity: VisualDensity.adaptivePlatformDensity,
      drawerTheme: const DrawerThemeData(width: drawerWidth),
      navigationDrawerTheme: const NavigationDrawerThemeData(
        indicatorSize: Size(drawerWidth - 2 * drawerTilePadding, 56),
      ),
      extensions: [DesignDecor(design)],
    );
    if (design == AppDesign.classic) return base;
    final text = base.textTheme;
    final rounded = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );
    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      textTheme: text.copyWith(
        headlineMedium: text.headlineMedium?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
        ),
        headlineSmall: text.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 2,
        centerTitle: false,
        titleTextStyle: text.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLowest,
        shape: rounded.copyWith(
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: .6)),
        ),
        clipBehavior: Clip.antiAlias,
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainer,
        indicatorColor: scheme.primaryContainer,
        elevation: 0,
      ),
      navigationDrawerTheme: base.navigationDrawerTheme.copyWith(
        indicatorColor: scheme.primaryContainer,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: const StadiumBorder(),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
    );
  }
}
