import 'package:flutter/material.dart';

// Sade tasarim: duz yuzeyler, yuksek kontrast, tek vurgu rengi (logodaki mor).
// PDF sayfalari hicbir temada ters cevrilmez.
class AppTheme {
  static const Color violet = Color(0xFF6C4DFF);
  static const Color lilac = Color(0xFFB69CFF);

  static bool isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

  static Color bg(BuildContext c) =>
      isDark(c) ? const Color(0xFF0E0F14) : const Color(0xFFF5F6FB);

  static Color card(BuildContext c) =>
      isDark(c) ? const Color(0xFF1A1C24) : Colors.white;

  static Color line(BuildContext c) =>
      isDark(c) ? Colors.white.withValues(alpha: 0.09) : const Color(0xFFE6E8F0);

  static Color accent(BuildContext c) => isDark(c) ? lilac : violet;

  static Color text(BuildContext c) =>
      isDark(c) ? const Color(0xFFF2F3F7) : const Color(0xFF14151F);

  static Color sub(BuildContext c) =>
      isDark(c) ? const Color(0xFF9A9FB2) : const Color(0xFF667085);

  static Color onAccent(BuildContext c) =>
      isDark(c) ? const Color(0xFF1A1033) : Colors.white;

  // Eski adlar (diger ekranlar kullaniyor)
  static Color glass(BuildContext c) => card(c);
  static Color glassBorder(BuildContext c) => line(c);
  static List<Color> accentGradient(BuildContext c) =>
      isDark(c) ? const [lilac, Color(0xFF9D80FF)] : const [Color(0xFF7C60FF), violet];
  static List<Color> bgGradient(bool dark) => dark
      ? const [Color(0xFF0E0F14), Color(0xFF0E0F14)]
      : const [Color(0xFFF5F6FB), Color(0xFFF5F6FB)];

  static ThemeData data(Brightness b) {
    final dark = b == Brightness.dark;
    final base = ColorScheme.fromSeed(seedColor: violet, brightness: b);
    final scheme = dark
        ? base.copyWith(primary: lilac, onPrimary: const Color(0xFF1A1033))
        : base.copyWith(primary: violet, onPrimary: Colors.white);
    final bgc = dark ? const Color(0xFF0E0F14) : const Color(0xFFF5F6FB);
    final cardc = dark ? const Color(0xFF1A1C24) : Colors.white;
    final linec = dark ? Colors.white.withValues(alpha: 0.09) : const Color(0xFFE6E8F0);
    final txt = dark ? const Color(0xFFF2F3F7) : const Color(0xFF14151F);
    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
      scaffoldBackgroundColor: bgc,
      appBarTheme: AppBarTheme(
        backgroundColor: bgc,
        foregroundColor: txt,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: txt),
      ),
      cardTheme: CardThemeData(
        color: cardc,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: linec),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cardc,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: linec),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: linec),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cardc,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardc,
        surfaceTintColor: Colors.transparent,
      ),
    );
  }
}
