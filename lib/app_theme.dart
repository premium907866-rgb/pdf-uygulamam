import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'app_settings.dart';

// Tema silindi: düz Material görünümü. Yeni tema gelince burada yapılacak.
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
  static const Color violet = Color(0xFF1976D2);
  static const Color lilac = Color(0xFF1976D2);

  static bool isDark(BuildContext c) => false;

  static Color bg(BuildContext c) => const Color(0xFFFAFAFA);
  static Color card(BuildContext c) => Colors.white;
  static Color line(BuildContext c) => const Color(0xFFE0E0E0);
  static Color accent(BuildContext c) => const Color(0xFF1976D2);
  static Color accentSoft(BuildContext c) => const Color(0xFFE3F2FD);
  static Color text(BuildContext c) => const Color(0xFF212121);
  static Color text2(BuildContext c) => const Color(0xFF424242);
  static Color sub(BuildContext c) => const Color(0xFF757575);
  static Color onAccent(BuildContext c) => Colors.white;

  static const BoxShadow shadow = BoxShadow(
    color: Color(0x14000000),
    blurRadius: 12,
    offset: Offset(0, 4),
  );

  // Eski adlar
  static Color glass(BuildContext c) => card(c);
  static Color glassBorder(BuildContext c) => line(c);
  static List<Color> accentGradient(BuildContext c) => const [Color(0xFF1976D2), Color(0xFF1976D2)];
  static List<Color> bgGradient(bool dark) => const [Color(0xFFFAFAFA), Color(0xFFFAFAFA)];

  static ThemeData data(Brightness b) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1976D2)),
      scaffoldBackgroundColor: const Color(0xFFFAFAFA),
    );
  }
}
