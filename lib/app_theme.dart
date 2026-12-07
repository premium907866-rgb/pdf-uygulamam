import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'app_settings.dart';

// Koyu platin tema: gece siyahı zemin, antrasit yüzeyler, elektrik mavisi vurgu.
class AppSettingsHolder {
  static void set(int v) {}
}

class IosScrollBehavior extends MaterialScrollBehavior {
  const IosScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());

  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) => child;
}

class AppTheme {
  static const Color night = Color(0xFF0B0C10);
  static const Color anthracite = Color(0xFF16181F);
  static const Color edge = Color(0xFF262A33);
  static const Color electric = Color(0xFF2F7BFF);
  static const Color ink = night;
  static const Color violet = electric;
  static const Color lilac = electric;

  static bool isDark(BuildContext c) => true;

  static Color bg(BuildContext c) => night;
  static Color card(BuildContext c) => anthracite;
  static Color line(BuildContext c) => edge;
  static Color accent(BuildContext c) => electric;
  static Color accentSoft(BuildContext c) => const Color(0xFF1B2740);
  static Color text(BuildContext c) => const Color(0xFFF2F4F8);
  static Color text2(BuildContext c) => const Color(0xFFC3C8D2);
  static Color sub(BuildContext c) => const Color(0xFF8A909C);
  static Color onAccent(BuildContext c) => Colors.white;

  static const BoxShadow shadow = BoxShadow(
    color: Color(0x66000000),
    blurRadius: 18,
    offset: Offset(0, 6),
  );

  static Color glass(BuildContext c) => const Color(0xCC16181F);
  static Color glassBorder(BuildContext c) => edge;
  static List<Color> accentGradient(BuildContext c) => const [electric, electric];
  static List<Color> bgGradient(bool dark) => const [night, night];

  static ThemeData data(Brightness b) {
    const txt = Color(0xFFF2F4F8);
    const scheme = ColorScheme.dark(
      primary: electric,
      onPrimary: Colors.white,
      secondary: Color(0xFF8AB4FF),
      onSecondary: night,
      surface: anthracite,
      onSurface: txt,
      outline: edge,
      error: Color(0xFFFF6B6B),
    );
    final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: Brightness.dark);
    final tt = base.textTheme.apply(bodyColor: txt, displayColor: txt);
    return base.copyWith(
      scaffoldBackgroundColor: night,
      canvasColor: anthracite,
      cardColor: anthracite,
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
        backgroundColor: night,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        foregroundColor: txt,
        titleTextStyle: TextStyle(color: txt, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3),
      ),
      cardTheme: const CardThemeData(
        color: anthracite,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(20))),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: anthracite,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(26))),
        titleTextStyle: TextStyle(color: txt, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3),
        contentTextStyle: TextStyle(color: Color(0xFFC3C8D2), fontSize: 15),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: anthracite,
        modalBackgroundColor: anthracite,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: Color(0xFF3A3F4B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      ),
      listTileTheme: const ListTileThemeData(iconColor: txt, textColor: txt),
      iconTheme: const IconThemeData(color: txt),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: electric,
          foregroundColor: Colors.white,
          minimumSize: const Size(64, 48),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xFF8AB4FF),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: txt,
          side: const BorderSide(color: edge),
          minimumSize: const Size(64, 48),
          shape: const StadiumBorder(),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: anthracite,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: const TextStyle(color: Color(0xFF8A909C)),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: edge)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: edge)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: electric, width: 1.5)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF262A33),
        contentTextStyle: const TextStyle(color: txt, fontSize: 14, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? electric : const Color(0xFF3A3F4B),
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: electric,
        inactiveTrackColor: Color(0xFF2E333D),
        thumbColor: electric,
        overlayColor: Color(0x292F7BFF),
        trackHeight: 4,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: electric),
      popupMenuTheme: PopupMenuThemeData(
        color: const Color(0xFF1C1F27),
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: const TextStyle(color: txt, fontSize: 15),
      ),
      dividerTheme: const DividerThemeData(color: edge, thickness: 1),
    );
  }
}
