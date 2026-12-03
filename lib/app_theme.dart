import 'package:flutter/material.dart';

import 'app_settings.dart';

class AppSettingsHolder {
  static void set(int v) {
    AppSettings.themeMode.value = v;
    AppSettings.save();
  }
}

// iOS gibi: yaylanan kaydirma, parlama yok.
class IosScrollBehavior extends MaterialScrollBehavior {
  const IosScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());

  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) => child;
}

// Lavanta tema: yumusak kartlar, tek vurgu rengi. PDF sayfalari hicbir temada ters cevrilmez.
class AppTheme {
  static const Color violet = Color(0xFF6D4AFF);
  static const Color lilac = Color(0xFFA78BFF);

  static bool isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

  static Color bg(BuildContext c) => isDark(c) ? const Color(0xFF0F0D1F) : const Color(0xFFF4F2FD);
  static Color card(BuildContext c) => isDark(c) ? const Color(0xFF1A1733) : Colors.white;
  static Color line(BuildContext c) => isDark(c) ? const Color(0xFF2A2650) : const Color(0xFFE7E3F6);
  static Color accent(BuildContext c) => isDark(c) ? lilac : violet;
  static Color accentSoft(BuildContext c) => isDark(c) ? const Color(0xFF2B2552) : const Color(0xFFE9E4FF);
  static Color text(BuildContext c) => isDark(c) ? const Color(0xFFF1EFFF) : const Color(0xFF1F1B3D);
  static Color text2(BuildContext c) => isDark(c) ? const Color(0xFFC9C5EA) : const Color(0xFF4B476B);
  static Color sub(BuildContext c) => isDark(c) ? const Color(0xFFA09CC4) : const Color(0xFF7D7A99);
  static Color onAccent(BuildContext c) => isDark(c) ? const Color(0xFF150F33) : Colors.white;

  static const BoxShadow shadow = BoxShadow(
    color: Color(0x47402E96),
    blurRadius: 30,
    offset: Offset(0, 12),
    spreadRadius: -18,
  );

  // Eski adlar
  static Color glass(BuildContext c) => card(c);
  static Color glassBorder(BuildContext c) => line(c);
  static List<Color> accentGradient(BuildContext c) =>
      isDark(c) ? const [lilac, Color(0xFF8C6DFF)] : const [Color(0xFF8266FF), violet];
  static List<Color> bgGradient(bool dark) =>
      dark ? const [Color(0xFF0F0D1F), Color(0xFF0F0D1F)] : const [Color(0xFFF4F2FD), Color(0xFFF4F2FD)];

  static ThemeData data(Brightness b) {
    final dark = b == Brightness.dark;
    final base = ColorScheme.fromSeed(seedColor: violet, brightness: b);
    final scheme = dark
        ? base.copyWith(primary: lilac, onPrimary: const Color(0xFF150F33))
        : base.copyWith(primary: violet, onPrimary: Colors.white);
    final bgc = dark ? const Color(0xFF0F0D1F) : const Color(0xFFF4F2FD);
    final cardc = dark ? const Color(0xFF1A1733) : Colors.white;
    final linec = dark ? const Color(0xFF2A2650) : const Color(0xFFE7E3F6);
    final soft = dark ? const Color(0xFF2B2552) : const Color(0xFFE9E4FF);
    final txt = dark ? const Color(0xFFF1EFFF) : const Color(0xFF1F1B3D);
    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
      scaffoldBackgroundColor: bgc,
      splashColor: scheme.primary.withValues(alpha: 0.10),
      highlightColor: Colors.transparent,
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      }),
      appBarTheme: AppBarTheme(
        backgroundColor: bgc,
        foregroundColor: txt,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: txt),
      ),
      cardTheme: CardThemeData(
        color: cardc,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: linec)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cardc,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide(color: linec)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide(color: linec)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide(color: scheme.primary, width: 1.6)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cardc,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardc,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? const Color(0xFF2A2650) : const Color(0xFF1F1B3D),
        contentTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: cardc,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 4,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
      chipTheme: ChipThemeData(
        backgroundColor: cardc,
        selectedColor: soft,
        side: BorderSide(color: linec),
        shape: const StadiumBorder(),
        labelStyle: TextStyle(fontWeight: FontWeight.w700, color: txt),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        ),
      ),
    );
  }
}
