import 'package:material_ui/material_ui.dart';

/// Font family registered by this package (assets under fonts/, SIL OFL).
const glFontFamily = 'packages/gl_ui/IBMPlexSansArabic';

/// GameLounge's own palette: night-blue surfaces, teal for play, amber for pause.
abstract final class GlColors {
  static const background = Color(0xFF0E1117);
  static const surface = Color(0xFF171C25);
  static const surfaceHigh = Color(0xFF212835);
  static const outline = Color(0xFF2E3746);
  static const text = Color(0xFFE8ECF2);
  static const textMuted = Color(0xFF8E99AB);
  static const teal = Color(0xFF2BD4B4);
  /// Chart marks on the dark surface: teal stepped down into the validated lightness band (dataviz check).
  static const chart = Color(0xFF1FB396);
  static const amber = Color(0xFFF2B33D);
  static const coral = Color(0xFFFF6B5E);
  static const slate = Color(0xFF5B6678);
}

ThemeData glTheme(Brightness brightness) {
  // Phase 1 ships the dark theme only; the parameter keeps room for a light variant.
  final scheme = ColorScheme.fromSeed(
    seedColor: GlColors.teal,
    brightness: Brightness.dark,
  ).copyWith(
    primary: GlColors.teal,
    onPrimary: GlColors.background,
    secondary: GlColors.amber,
    error: GlColors.coral,
    surface: GlColors.surface,
    onSurface: GlColors.text,
    outline: GlColors.outline,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: GlColors.background,
    fontFamily: glFontFamily,
    cardTheme: const CardThemeData(
      color: GlColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
        side: BorderSide(color: GlColors.outline),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: GlColors.surfaceHigh,
      border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12)), borderSide: BorderSide.none),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
        textStyle: const TextStyle(fontFamily: glFontFamily, fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
  );
}
