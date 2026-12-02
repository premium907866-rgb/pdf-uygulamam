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

// Uygulamanin giris noktasi. Alt menu: Ana Sayfa - Dosyalar - (+) - Araclar - Ayarlar.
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

  Widget _navItem(IconData icon, IconData sel, String label, {int? tab, VoidCallback? onTap}) {
    final on = tab != null && _index == tab;
    final color = on ? AppTheme.accent(context) : AppTheme.sub(context);
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: () {
          if (tab != null) {
            setState(() {
              if (tab == 0 && _index != 0) _homeVersion++;
              _index = tab;
            });
          } else if (onTap != null) {
            onTap();
          }
        },
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(on ? sel : icon, color: color, size: 24),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
            const SizedBox(height: 1),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: on ? 22 : 0,
              height: 2.5,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(2),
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
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
        child: SizedBox(
          height: 74,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 60,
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
                          _navItem(Icons.home_outlined, Icons.home_rounded, 'Ana Sayfa', tab: 0),
                          _navItem(Icons.folder_outlined, Icons.folder_rounded, 'Dosyalar', tab: 1),
                          const SizedBox(width: 70),
                          _navItem(Icons.build_outlined, Icons.build_rounded, 'Araçlar', tab: 2),
                          _navItem(
                            Icons.settings_outlined,
                            Icons.settings_rounded,
                            'Ayarlar',
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const SettingsPage()),
                            ),
                          ),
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
                  child: IndexedStack(
                    index: _index,
                    children: [
                      HomeDash(
                        key: ValueKey(_homeVersion),
                        onTools: () => setState(() => _index = 2),
                        onFiles: () => setState(() => _index = 1),
                        onDone: () {
                          if (mounted) setState(() => _homeVersion++);
                        },
                      ),
                      HomePage(key: ValueKey('files$_homeVersion')),
                      const ToolsScreen(),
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
