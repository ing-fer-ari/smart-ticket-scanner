import 'package:material_ui/material_ui.dart';

/// Tema Material 3: sobrio, alto contraste, pensado para leer números.
class AppTheme {
  static const seed = Color(0xFF1F5C99);

  /// Color para resaltar datos dudosos (ámbar), con variante oscura.
  static Color doubt(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? const Color(0xFF5A4300) : const Color(0xFFFFF1C7);
  static Color doubtBorder(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? const Color(0xFFFFC94D) : const Color(0xFFB27700);

  static Color confidenceColor(BuildContext context, double c, double threshold) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (c >= 0.85) return dark ? const Color(0xFF7BD88F) : const Color(0xFF1E7B34);
    if (c >= threshold) return dark ? const Color(0xFFB5D96B) : const Color(0xFF5B7A12);
    return dark ? const Color(0xFFFFB86B) : const Color(0xFFB25000);
  }

  static ThemeData _base(Brightness b) {
    final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: b);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      visualDensity: VisualDensity.standard,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 1,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        isDense: true,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.symmetric(horizontal: 16)),
    );
  }

  static ThemeData light() => _base(Brightness.light);
  static ThemeData dark() => _base(Brightness.dark);
}
