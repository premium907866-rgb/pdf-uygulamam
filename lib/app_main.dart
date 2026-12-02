import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'app_theme.dart';
import 'create_hub.dart';
import 'home_hero.dart';
import 'home_page.dart';
import 'open_handler.dart';
import 'settings_page.dart';
import 'tools_screen.dart';

// Uygulamanin giris noktasi. Alt capsule menu: Ana - (+) - Araclar.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PdfMasterShellApp());
}

class PdfMasterShellApp extends StatelessWidget {
  const PdfMasterShellApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: AppSettings.themeMode,
      builder: (context, m, _) {
        final mode = m == 1
            ? ThemeMode.light
            : (m == 2 ? ThemeMode.dark : ThemeMode.system);
        return MaterialApp(
          title: 'PDF Master',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.data(Brightness.light),
          darkTheme: AppTheme.data(Brightness.dark),
          themeMode: mode,
          home: const AppShell(),
        );
      },
    );
  }
}

// Arka planda hafif isiltilar.
class _GlowPainter extends CustomPainter {
  final bool dark;
  _GlowPainter(this.dark);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final c1 = dark ? const Color(0xFFD4AF37) : const Color(0xFFFF8AD8);
    final c2 = dark ? const Color(0xFF6C5CE7) : const Color(0xFF7C4DFF);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          colors: [c1.withValues(alpha: dark ? 0.10 : 0.22), Colors.transparent],
        ).createShader(Rect.fromCircle(center: Offset(w * 0.9, h * 0.04), radius: w * 0.9)),
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          colors: [c2.withValues(alpha: dark ? 0.12 : 0.18), Colors.transparent],
        ).createShader(Rect.fromCircle(center: Offset(w * 0.05, h * 0.95), radius: w * 0.85)),
    );
  }

  @override
  bool shouldRepaint(covariant _GlowPainter old) => old.dark != dark;
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  int _homeVersion = 0;
  bool _heroOpen = true;

  @override
  void initState() {
    super.initState();
    AppSettings.load();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) OpenHandler.start(context);
    });
  }

  ThemeData _glassTheme(BuildContext context) {
    final t = Theme.of(context);
    final glass = AppTheme.glass(context);
    final border = AppTheme.glassBorder(context);
    return t.copyWith(
      scaffoldBackgroundColor: Colors.transparent,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w600,
          color: AppTheme.text(context),
        ),
      ),
      cardTheme: CardThemeData(
        color: glass,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: glass,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: border),
        ),
      ),
    );
  }

  String _greet() {
    final h = DateTime.now().hour;
    if (h < 5) return 'İyi geceler';
    if (h < 12) return 'Günaydın';
    if (h < 18) return 'İyi günler';
    return 'İyi akşamlar';
  }

  void _toggleTheme(bool dark) {
    AppSettings.themeMode.value = dark ? 1 : 2;
    AppSettings.save();
  }

  Widget _header(bool dark) {
    final txt = AppTheme.text(context);
    final sub = AppTheme.sub(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 6, 2),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFFF5C7A), Color(0xFFE5173F)],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFE5173F).withValues(alpha: 0.35),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white, size: 26),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _greet(),
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: txt),
                ),
                Text(
                  'BELGELERİN HAZIR',
                  style: TextStyle(fontSize: 10.5, letterSpacing: 2.0, color: sub),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: dark ? 'Aydınlık tema' : 'Karanlık tema',
            icon: Icon(
              dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              color: AppTheme.accent(context),
              size: 24,
            ),
            onPressed: () => _toggleTheme(dark),
          ),
          IconButton(
            tooltip: 'Ayarlar',
            icon: Icon(Icons.settings_outlined, color: AppTheme.accent(context), size: 25),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsPage()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _navItem(int i, IconData icon, IconData sel, String label) {
    final on = _index == i;
    final color = on ? AppTheme.accent(context) : AppTheme.sub(context);
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: () {
          setState(() {
            if (i == 0 && _index != 0) _homeVersion++;
            _index = i;
          });
        },
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(on ? sel : icon, color: color, size: 24),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bottomBar(bool dark) {
    final grad = AppTheme.accentGradient(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
        child: SizedBox(
          height: 74,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 58,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(30),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(30),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: dark
                              ? [
                                  Colors.white.withValues(alpha: 0.12),
                                  Colors.white.withValues(alpha: 0.05),
                                ]
                              : [
                                  Colors.white.withValues(alpha: 0.85),
                                  Colors.white.withValues(alpha: 0.60),
                                ],
                        ),
                        border: Border.all(color: AppTheme.glassBorder(context)),
                      ),
                      child: Row(
                        children: [
                          _navItem(0, Icons.home_outlined, Icons.home_rounded, 'Ana'),
                          const SizedBox(width: 84),
                          _navItem(1, Icons.grid_view_outlined, Icons.grid_view_rounded, 'Araçlar'),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                child: GestureDetector(
                  onTap: () async {
                    await CreateHub.show(context);
                    if (mounted) setState(() => _homeVersion++);
                  },
                  child: Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: grad,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: grad[1].withValues(alpha: 0.45),
                          blurRadius: 16,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Icon(Icons.add_rounded, size: 36, color: AppTheme.onAccent(context)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool _onScroll(ScrollNotification n) {
    if (_index != 0 || n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    if (n is! ScrollUpdateNotification) return false;
    final px = n.metrics.pixels;
    final d = n.scrollDelta ?? 0;
    if (_heroOpen && px > 160 && d > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _heroOpen) setState(() => _heroOpen = false);
      });
    } else if (!_heroOpen && px <= 1 && d < 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_heroOpen) setState(() => _heroOpen = true);
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    final bg = AppTheme.bgGradient(dark);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: bg.first,
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: bg,
            ),
          ),
          child: Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: _GlowPainter(dark))),
              SafeArea(
                bottom: false,
                child: Theme(
                  data: _glassTheme(context),
                  child: Column(
                    children: [
                      _header(dark),
                      if (_index == 0)
                        ClipRect(
                          child: AnimatedSize(
                            duration: const Duration(milliseconds: 240),
                            curve: Curves.easeOut,
                            alignment: Alignment.topCenter,
                            child: _heroOpen
                                ? HomeHero(
                                    onTools: () => setState(() => _index = 1),
                                    onDone: () {
                                      if (mounted) setState(() => _homeVersion++);
                                    },
                                  )
                                : const SizedBox(width: double.infinity),
                          ),
                        ),
                      Expanded(
                        child: NotificationListener<ScrollNotification>(
                          onNotification: _onScroll,
                          child: IndexedStack(
                            index: _index,
                            children: [
                              HomePage(key: ValueKey(_homeVersion)),
                              const ToolsScreen(),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: Container(
          color: dark ? const Color(0xFF0E1016) : const Color(0xFFF1ECFF),
          child: _bottomBar(dark),
        ),
      ),
    );
  }
}
