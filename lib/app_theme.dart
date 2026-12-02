import 'package:flutter/material.dart';

import 'app_settings.dart';

class AppSettingsHolder {
  static void set(int v) {
    AppSettings.themeMode.value = v;
    AppSettings.save();
  }
}

/// PDF Master için Paplio ZIP tasarımından uyarlanan ortak görsel dil.
/// Açık temada lavanta zemin + mürekkep rengi metin + canlı mor vurgu;
/// koyu temada aynı mor karakter korunur. PDF sayfalarının kendi renkleri değişmez.
class AppTheme {
  // ZIP içindeki kaynak tasarımın ana paleti.
  static const Color ink = Color(0xFF14112A);
  static const Color inkSoft = Color(0xFF2A2450);
  static const Color violet = Color(0xFF6C4CF1);
  static const Color violetDeep = Color(0xFF4A2FD6);
  static const Color lilac = Color(0xFFA78BFA);
  static const Color lilacSoft = Color(0xFFEDE8FF);
  static const Color lavender = Color(0xFFF3F0FF);
  static const Color cream = Color(0xFFFFF9EF);
  static const Color butter = Color(0xFFFFE86B);
  static const Color mint = Color(0xFFC6F5D9);
  static const Color peach = Color(0xFFFFE3C7);
  static const Color sky = Color(0xFFC9E8FF);

  static bool isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

  static Color bg(BuildContext c) => isDark(c) ? const Color(0xFF100E20) : const Color(0xFFF4F1FF);
  static Color card(BuildContext c) => isDark(c) ? const Color(0xFF1D1935) : Colors.white;
  static Color line(BuildContext c) => isDark(c) ? const Color(0xFF342C59) : const Color(0xFFE8E2FA);
  static Color accent(BuildContext c) => isDark(c) ? const Color(0xFFAA96FF) : violet;
  static Color accentSoft(BuildContext c) => isDark(c) ? const Color(0xFF302653) : lilacSoft;
  static Color text(BuildContext c) => isDark(c) ? const Color(0xFFF6F2FF) : ink;
  static Color text2(BuildContext c) => isDark(c) ? const Color(0xFFD0C8EA) : inkSoft;
  static Color sub(BuildContext c) => isDark(c) ? const Color(0xFFA69DBF) : const Color(0xFF77718F);
  static Color onAccent(BuildContext c) => Colors.white;

  static const BoxShadow shadow = BoxShadow(
    color: Color(0x286C4CF1),
    blurRadius: 32,
    offset: Offset(0, 12),
    spreadRadius: -12,
  );

  static Color glass(BuildContext c) => card(c);
  static Color glassBorder(BuildContext c) => line(c);
  static List<Color> accentGradient(BuildContext c) => isDark(c)
      ? const [Color(0xFF9B83FF), Color(0xFF6C4CF1)]
      : const [Color(0xFF7D5CFF), Color(0xFF5636E8)];
  static List<Color> bgGradient(bool dark) => dark
      ? const [Color(0xFF100E20), Color(0xFF17132C)]
      : const [Color(0xFFEFE9FF), Color(0xFFF4F1FF)];

  static ThemeData data(Brightness b) {
    final dark = b == Brightness.dark;
    final bgc = dark ? const Color(0xFF100E20) : const Color(0xFFF4F1FF);
    final cardc = dark ? const Color(0xFF1D1935) : Colors.white;
    final linec = dark ? const Color(0xFF342C59) : const Color(0xFFE8E2FA);
    final txt = dark ? const Color(0xFFF6F2FF) : ink;
    final muted = dark ? const Color(0xFFA69DBF) : const Color(0xFF77718F);
    final primary = dark ? const Color(0xFFAA96FF) : violet;
    final scheme = ColorScheme.fromSeed(
      seedColor: violet,
      brightness: b,
    ).copyWith(
      primary: primary,
      onPrimary: Colors.white,
      secondary: dark ? const Color(0xFFD1C5FF) : const Color(0xFF8B73F8),
      surface: cardc,
      onSurface: txt,
      outline: linec,
    );

    final roundedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(17),
      borderSide: BorderSide(color: linec),
    );
    final focusedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(17),
      borderSide: BorderSide(color: primary, width: 1.7),
    );

    final baseText = ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
    ).textTheme;

    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
      scaffoldBackgroundColor: bgc,
      canvasColor: bgc,
      dividerColor: linec,
      splashColor: primary.withValues(alpha: 0.08),
      highlightColor: primary.withValues(alpha: 0.05),
      textTheme: baseText.copyWith(
        headlineLarge: baseText.headlineLarge?.copyWith(color: txt, fontWeight: FontWeight.w800, letterSpacing: -0.8),
        headlineMedium: baseText.headlineMedium?.copyWith(color: txt, fontWeight: FontWeight.w800, letterSpacing: -0.5),
        headlineSmall: baseText.headlineSmall?.copyWith(color: txt, fontWeight: FontWeight.w800, letterSpacing: -0.3),
        titleLarge: baseText.titleLarge?.copyWith(color: txt, fontWeight: FontWeight.w800, letterSpacing: -0.25),
        titleMedium: baseText.titleMedium?.copyWith(color: txt, fontWeight: FontWeight.w700),
        titleSmall: baseText.titleSmall?.copyWith(color: txt, fontWeight: FontWeight.w700),
        bodyLarge: baseText.bodyLarge?.copyWith(color: txt, height: 1.42),
        bodyMedium: baseText.bodyMedium?.copyWith(color: txt, height: 1.4),
        bodySmall: baseText.bodySmall?.copyWith(color: muted, height: 1.35),
        labelLarge: baseText.labelLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: 0.1),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: bgc,
        foregroundColor: txt,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: txt),
      ),
      cardTheme: CardThemeData(
        color: cardc,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: linec, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),
      iconTheme: IconThemeData(color: muted),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cardc,
        hintStyle: TextStyle(color: muted, fontWeight: FontWeight.w500),
        prefixIconColor: muted,
        suffixIconColor: muted,
        contentPadding: const EdgeInsets.symmetric(horizontal: 17, vertical: 15),
        border: roundedBorder,
        enabledBorder: roundedBorder,
        focusedBorder: focusedBorder,
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: const BorderSide(color: Color(0xFFE5484D)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.1),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: cardc,
          foregroundColor: txt,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: linec),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          side: BorderSide(color: linec),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: cardc,
        selectedColor: primary,
        secondarySelectedColor: primary,
        disabledColor: linec,
        labelStyle: TextStyle(color: txt, fontWeight: FontWeight.w700),
        secondaryLabelStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        shape: StadiumBorder(side: BorderSide(color: linec)),
        side: BorderSide(color: linec),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        elevation: 5,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(19)),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: cardc,
        selectedItemColor: primary,
        unselectedItemColor: muted,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
        selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11),
        unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 11),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cardc,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardc,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: TextStyle(color: txt, fontSize: 19, fontWeight: FontWeight.w800),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: dark ? const Color(0xFF302653) : ink,
        contentTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: primary),
    );
  }
}
