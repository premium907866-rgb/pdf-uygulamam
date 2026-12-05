import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'app_settings.dart';

// Tek açık tema. Koyu mod yok.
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
  static const Color violet = Color(0xFF1558E8);
  static const Color lilac = Color(0xFF1558E8);

  static bool isDark(BuildContext c) => false;

  static Color bg(BuildContext c) => const Color(0xFFF4F5FC);
  static Color card(BuildContext c) => Colors.white;
  static Color line(BuildContext c) => const Color(0xFFE9EAF3);
  static Color accent(BuildContext c) => const Color(0xFF1558E8);
  static Color accentSoft(BuildContext c) => const Color(0xFFE4ECFF);
  static Color text(BuildContext c) => const Color(0xFF101D43);
  static Color text2(BuildContext c) => const Color(0xFF2B3557);
  static Color sub(BuildContext c) => const Color(0xFF78839F);
  static Color onAccent(BuildContext c) => Colors.white;

  static const BoxShadow shadow = BoxShadow(
    color: Color(0x14101D43),
    blurRadius: 12,
    offset: Offset(0, 4),
  );

  // Eski adlar
  static Color glass(BuildContext c) => card(c);
  static Color glassBorder(BuildContext c) => line(c);
  static List<Color> accentGradient(BuildContext c) => const [Color(0xFF1558E8), Color(0xFF1558E8)];
  static List<Color> bgGradient(bool dark) => const [Color(0xFFF4F5FC), Color(0xFFF4F5FC)];

  static ThemeData data(Brightness b) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1558E8)),
      scaffoldBackgroundColor: const Color(0xFFF4F5FC),
      cardColor: Colors.white,
      dividerColor: const Color(0xFFE9EAF3),
    );
  }
}
