import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

class AppSettingsHolder {
  static void set(int v) {}
}

class IosScrollBehavior extends MaterialScrollBehavior {
  const IosScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics();

  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) => child;
}

class _Pal {
  final Color bg, card, fill, line, accent, accentSoft, text, text2, sub, onAccent, secondary, segment;
  const _Pal({
    required this.bg,
    required this.card,
    required this.fill,
    required this.line,
    required this.accent,
    required this.accentSoft,
    required this.text,
    required this.text2,
    required this.sub,
    required this.onAccent,
    required this.secondary,
    required this.segment,
  });
}

// Paperline teması: lacivert metin, mavi ana vurgu, yuvarlatılmış yüzeyler, ince ayraçlar.
// Açık ve koyu şema; seçim Ayarlar > Tema'dan yapılır.
class AppTheme {
  // Marka renkleri
  static const Color blue = Color(0xFF305BEA);
  static const Color navy = Color(0xFF18233A);
  static const Color purple = Color(0xFF5146B8);
  static const Color gold = Color(0xFFFFC94A);
  static const Color red = Color(0xFFE84F55);
  static const Color amber = Color(0xFFFFB938);
  static const Color danger = Color(0xFFD84B55);

  // Eski adlar (diğer dosyalar kullanıyor)
  static const Color night = Color(0xFF131722);
  static const Color anthracite = Color(0xFF1B2130);
  static const Color edge = Color(0xFF2B3344);
  static const Color electric = blue;
  static const Color ink = navy;
  static const Color violet = blue;
  static const Color lilac = blue;

  static const _Pal _light = _Pal(
    bg: Color(0xFFF5F5F7),
    card: Color(0xFFFFFFFF),
    fill: Color(0xFFECECF0),
    line: Color(0xFFE2E2E6),
    accent: blue,
    accentSoft: Color(0xFFE9EFFF),
    text: Color(0xFF1D1D1F),
    text2: Color(0xFF3A3A3F),
    sub: Color(0xFF6E6E73),
    onAccent: Colors.white,
    secondary: purple,
    segment: Color(0xFF1D1D1F),
  );

  static const _Pal _dark = _Pal(
    bg: Color(0xFF000000),
    card: Color(0xFF101012),
    fill: Color(0xFF1C1C1F),
    line: Color(0xFF232326),
    accent: Color(0xFF2F6BFF),
    accentSoft: Color(0xFF26262B),
    text: Color(0xFFF5F5F7),
    text2: Color(0xFFD2D2D8),
    sub: Color(0xFF98989F),
    onAccent: Colors.white,
    secondary: Color(0xFFB7B2FF),
    segment: Color(0xFFF5F5F7),
  );

  static _Pal _of(BuildContext c) => Theme.of(c).brightness == Brightness.dark ? _dark : _light;

  static bool isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

  static Color bg(BuildContext c) => _of(c).bg;
  static Color card(BuildContext c) => _of(c).card;
  static Color fill(BuildContext c) => _of(c).fill;
  static Color line(BuildContext c) => _of(c).line;
  static Color accent(BuildContext c) => _of(c).accent;
  static Color accentSoft(BuildContext c) => _of(c).accentSoft;
  static Color text(BuildContext c) => _of(c).text;
  static Color text2(BuildContext c) => _of(c).text2;
  static Color sub(BuildContext c) => _of(c).sub;
  static Color onAccent(BuildContext c) => _of(c).onAccent;
  static Color segment(BuildContext c) => _of(c).segment;

  static const BoxShadow shadow = BoxShadow(
    color: Color(0x1417254A),
    blurRadius: 18,
    offset: Offset(0, 6),
  );

  static Color glass(BuildContext c) => _of(c).card.withValues(alpha: 0.8);
  static Color glassBorder(BuildContext c) => _of(c).line;
  static List<Color> accentGradient(BuildContext c) => [_of(c).accent, _of(c).accent];
  static List<Color> bgGradient(bool dark) => dark ? const [Color(0xFF000000), Color(0xFF000000)] : const [Color(0xFFF5F5F7), Color(0xFFF5F5F7)];

  static ThemeData data(Brightness b) {
    final dark = b == Brightness.dark;
    final p = dark ? _dark : _light;
    final scheme = (dark ? const ColorScheme.dark() : const ColorScheme.light()).copyWith(
      primary: p.accent,
      onPrimary: p.onAccent,
      primaryContainer: p.accentSoft,
      onPrimaryContainer: p.text,
      secondary: p.secondary,
      onSecondary: p.onAccent,
      secondaryContainer: p.accentSoft,
      onSecondaryContainer: p.text,
      surface: p.card,
      onSurface: p.text,
      onSurfaceVariant: p.sub,
      surfaceContainerHighest: p.fill,
      surfaceContainerHigh: p.fill,
      surfaceContainer: p.card,
      surfaceContainerLow: p.card,
      outline: p.line,
      outlineVariant: p.line,
      error: dark ? const Color(0xFFFF8A8F) : danger,
    );
    final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: b);
    final tt = base.textTheme.apply(bodyColor: p.text, displayColor: p.text);
    return base.copyWith(
      scaffoldBackgroundColor: p.bg,
      canvasColor: p.card,
      cardColor: p.card,
      dividerColor: p.line,
      textTheme: tt.copyWith(
        headlineSmall: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.4),
        titleLarge: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.3),
        titleMedium: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        titleSmall: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        labelLarge: tt.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: p.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        foregroundColor: p.text,
        iconTheme: IconThemeData(color: p.text),
        actionsIconTheme: IconThemeData(color: p.text),
        titleTextStyle: TextStyle(color: p.text, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.2),
      ),
      cardTheme: CardThemeData(
        color: p.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(20))),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(24))),
        titleTextStyle: TextStyle(color: p.text, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.2),
        contentTextStyle: TextStyle(color: p.text2, fontSize: 15),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.card,
        modalBackgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: p.line,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      ),
      listTileTheme: ListTileThemeData(iconColor: p.text, textColor: p.text),
      iconTheme: IconThemeData(color: p.text),
      dividerTheme: DividerThemeData(color: p.line, thickness: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.accent,
          foregroundColor: p.onAccent,
          minimumSize: const Size(64, 48),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.accent,
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.text,
          side: BorderSide(color: p.line),
          minimumSize: const Size(64, 48),
          shape: const StadiumBorder(),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.fill,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: TextStyle(color: p.sub),
        prefixIconColor: p.sub,
        suffixIconColor: p.sub,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: p.accent, width: 1.5)),
      ),
      // Material snackbar olculeri: 14 punto, tek satir 48dp, kenarlardan 16dp.
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? const Color(0xFF2C2C31) : const Color(0xFF2F2F33),
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w400),
        actionTextColor: const Color(0xFF8FB8FF),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.accent : p.line,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: p.accent,
        inactiveTrackColor: p.line,
        thumbColor: p.accent,
        overlayColor: p.accent.withValues(alpha: 0.16),
        trackHeight: 4,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.fill,
        selectedColor: p.accent,
        side: BorderSide.none,
        labelStyle: TextStyle(color: p.text, fontWeight: FontWeight.w600),
        shape: const StadiumBorder(),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: p.accent),
      popupMenuTheme: PopupMenuThemeData(
        color: p.card,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: TextStyle(color: p.text, fontSize: 15),
      ),
    );
  }
}
