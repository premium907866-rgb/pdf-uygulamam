import 'package:flutter/material.dart';

// Aydinlik / karanlik tema renkleri. PDF sayfalari hicbir temada ters cevrilmez.
class AppTheme {
  static const Color gold = Color(0xFFD4AF37);
  static const Color violet = Color(0xFF7C4DFF);

  static bool isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

  static Color accent(BuildContext c) => isDark(c) ? gold : violet;

  static Color text(BuildContext c) =>
      isDark(c) ? const Color(0xFFF3EFE6) : const Color(0xFF1D1740);

  static Color sub(BuildContext c) =>
      isDark(c) ? const Color(0xFF9AA0B4) : const Color(0xFF6B6590);

  static Color onAccent(BuildContext c) =>
      isDark(c) ? const Color(0xFF1A1405) : Colors.white;

  static Color glass(BuildContext c) =>
      isDark(c) ? Colors.white.withValues(alpha: 0.06) : Colors.white.withValues(alpha: 0.66);

  static Color glassBorder(BuildContext c) =>
      isDark(c) ? Colors.white.withValues(alpha: 0.13) : Colors.white.withValues(alpha: 0.95);

  static List<Color> accentGradient(BuildContext c) => isDark(c)
      ? const [Color(0xFFF6DE98), Color(0xFFD4AF37), Color(0xFFB98B2A)]
      : const [Color(0xFF9B7BFF), Color(0xFF7C4DFF), Color(0xFF5B3BE0)];

  static List<Color> bgGradient(bool dark) => dark
      ? const [Color(0xFF0A0B12), Color(0xFF0F1120), Color(0xFF181B2E)]
      : const [Color(0xFFF3EEFF), Color(0xFFE8E3FF), Color(0xFFFBE8F4)];

  static ThemeData data(Brightness b) {
    final dark = b == Brightness.dark;
    final base = ColorScheme.fromSeed(
      seedColor: dark ? const Color(0xFF8A93A6) : violet,
      brightness: b,
    );
    final scheme = dark
        ? base.copyWith(primary: gold, onPrimary: const Color(0xFF1A1405))
        : base.copyWith(primary: violet, onPrimary: Colors.white);
    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
    );
  }
}
