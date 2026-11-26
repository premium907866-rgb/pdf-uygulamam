import 'dart:ui';

import 'package:flutter/material.dart';

import 'home_page.dart';
import 'open_handler.dart';
import 'tools_screen.dart';

// Uygulamanin giris noktasi. Alt menude "Ana" ve "Araclar" sekmeleri bulunur.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PdfMasterShellApp());
}

class PdfMasterShellApp extends StatelessWidget {
  const PdfMasterShellApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PDF Master',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF7E57C2),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const AppShell(),
    );
  }
}

// Arka plandaki yumusak mor dalgalar.
class _WavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    Path wave(double y0, double amp, double phase) {
      final p = Path()..moveTo(0, y0);
      p.cubicTo(w * 0.25, y0 - amp + phase, w * 0.5, y0 + amp, w * 0.75, y0 - amp * 0.4 + phase);
      p.cubicTo(w * 0.88, y0 - amp * 0.8, w * 0.96, y0 - amp * 0.2, w, y0 - amp * 0.6);
      return p;
    }

    final glow = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFF7C4DFF).withValues(alpha: 0.28),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: Offset(w * 0.7, h * 0.18), radius: w * 0.9));
    canvas.drawRect(Offset.zero & size, glow);

    for (var i = 0; i < 4; i++) {
      final y = h * (0.16 + i * 0.07);
      final path = wave(y, 46 + i * 8, i * 10.0);
      final fill = Path.from(path)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
      canvas.drawPath(
        fill,
        Paint()..color = const Color(0xFF6A3DE8).withValues(alpha: 0.035),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = const Color(0xFFB388FF).withValues(alpha: 0.16 - i * 0.025),
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) OpenHandler.start(context);
    });
  }

  // Ana ve Araclar ekranlari icin koyu, seffaf (cam) tema.
  ThemeData _glassTheme(BuildContext context) {
    final white06 = Colors.white.withValues(alpha: 0.06);
    final white12 = Colors.white.withValues(alpha: 0.12);
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF7E57C2),
        brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: Colors.transparent,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
      cardTheme: CardThemeData(
        color: white06,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: white12),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: white06,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: white12),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: white12),
        ),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            height: 52,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  margin: const EdgeInsets.only(top: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(13),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF9575FF), Color(0xFF4527A0)],
                    ),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF7C4DFF).withValues(alpha: 0.5),
                        blurRadius: 14,
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'PDF',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                const Positioned(
                  right: 0,
                  top: -2,
                  child: Icon(Icons.workspace_premium, color: Color(0xFFFFC107), size: 20),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'PDF Master ',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                  ),
                  TextSpan(
                    text: 'Premium',
                    style: TextStyle(color: Color(0xFFFFC107), fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              style: TextStyle(fontSize: 22),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            tooltip: 'Ayarlar',
            icon: const Icon(Icons.settings_outlined, color: Color(0xFFB388FF), size: 28),
            onPressed: () => showAboutDialog(
              context: context,
              applicationName: 'PDF Master Premium',
              applicationVersion: '1.0.0',
              children: const [Text('Tüm PDF işlemleri tek uygulamada.')],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF07050F),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF07050F),
              Color(0xFF120A2E),
              Color(0xFF1E0F4A),
            ],
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(child: CustomPaint(painter: _WavePainter())),
            SafeArea(
              bottom: false,
              child: Theme(
                data: _glassTheme(context),
                child: Column(
                  children: [
                    _header(),
                    Expanded(
                      child: IndexedStack(
                        index: _index,
                        children: [
                          HomePage(key: ValueKey(_homeVersion)),
                          const ToolsScreen(),
                        ],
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
        color: const Color(0xFF0B0720),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(34),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(34),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.16),
                    ),
                  ),
                  child: NavigationBarTheme(
                    data: NavigationBarThemeData(
                      backgroundColor: Colors.transparent,
                      indicatorColor:
                          const Color(0xFFB388FF).withValues(alpha: 0.28),
                      indicatorShape: const StadiumBorder(),
                    ),
                    child: NavigationBar(
                      backgroundColor: Colors.transparent,
                      elevation: 0,
                      selectedIndex: _index,
                      onDestinationSelected: (i) {
                        setState(() {
                          // Ana sekmeye donulunce kutuphane listesi yenilensin.
                          if (i == 0 && _index != 0) _homeVersion++;
                          _index = i;
                        });
                      },
                      destinations: const [
                        NavigationDestination(
                          icon: Icon(Icons.home_outlined),
                          selectedIcon: Icon(Icons.home_rounded),
                          label: 'Ana',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.grid_view_outlined),
                          selectedIcon: Icon(Icons.grid_view_rounded),
                          label: 'Araçlar',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
