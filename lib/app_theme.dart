import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'app_settings.dart';

// Tek açık tema: platin zemin, gece siyahı yazı ve vurgu. Koyu mod yok.
class AppSettingsHolder {
  static void set(int v) {}
}

// Yaylanan kaydırma, parlama yok.
class IosScrollBehavior extends MaterialScrollBehavior {
  const IosScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());

  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) => child;
}

class AppTheme {
  static const Color ink = Color(0xFF0B0C10);
  static const Color platinum = Color(0xFFF1F2F4);
  static const Color violet = ink;
  static const Color lilac = ink;

  static bool isDark(BuildContext c) => false;

  static Color bg(BuildContext c) => platinum;
  static Color card(BuildContext c) => Colors.white;
  static Color line(BuildContext c) => const Color(0xFFE3E5E9);
  static Color accent(BuildContext c) => ink;
  static Color accentSoft(BuildContext c) => const Color(0xFFE7E9ED);
  static Color text(BuildContext c) => ink;
  static Color text2(BuildContext c) => const Color(0xFF3A3D46);
  static Color sub(BuildContext c) => const Color(0xFF7C818C);
  static Color onAccent(BuildContext c) => Colors.white;

  static const BoxShadow shadow = BoxShadow(
    color: Color(0x14000000),
    blurRadius: 18,
    offset: Offset(0, 6),
  );

  // Eski adlar
  static Color glass(BuildContext c) => card(c);
  static Color glassBorder(BuildContext c) => line(c);
  static List<Color> accentGradient(BuildContext c) => const [ink, ink];
  static List<Color> bgGradient(bool dark) => const [platinum, platinum];

  static ThemeData data(Brightness b) {
    const scheme = ColorScheme.light(
      primary: ink,
      onPrimary: Colors.white,
      secondary: Color(0xFF3A3D46),
      onSecondary: Colors.white,
      surface: Colors.white,
      onSurface: ink,
      outline: Color(0xFFE3E5E9),
      error: Color(0xFFD64545),
    );
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    final tt = base.textTheme.apply(bodyColor: ink, displayColor: ink);
    const edge = Color(0xFFE3E5E9);
    const handle = Color(0xFFD3D6DC);
    return base.copyWith(
      scaffoldBackgroundColor: platinum,
      cardColor: Colors.white,
      dividerColor: edge,
      textTheme: tt.copyWith(
        headlineSmall: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5),
        titleLarge: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.4),
        titleMedium: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2),
        titleSmall: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        labelLarge: tt.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        foregroundColor: ink,
        titleTextStyle: TextStyle(color: ink, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(20))),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(26))),
        titleTextStyle: TextStyle(color: ink, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        modalBackgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: handle,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: ink,
          foregroundColor: Colors.white,
          minimumSize: const Size(64, 48),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: ink,
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          side: const BorderSide(color: edge),
          minimumSize: const Size(64, 48),
          shape: const StadiumBorder(),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: const TextStyle(color: Color(0xFF7C818C)),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: edge)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: edge)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: ink, width: 1.5)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink,
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? ink : const Color(0xFFD3D6DC),
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: ink,
        inactiveTrackColor: Color(0xFFD9DCE2),
        thumbColor: ink,
        overlayColor: Color(0x1F0B0C10),
        trackHeight: 4,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: ink),
      popupMenuTheme: PopupMenuThemeData(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      dividerTheme: const DividerThemeData(color: edge, thickness: 1),
    );
  }
}
