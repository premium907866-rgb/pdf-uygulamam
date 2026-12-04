import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'app_theme.dart';
import 'files_screen.dart';
import 'home_hero.dart';
import 'open_handler.dart';
import 'settings_page.dart';
import 'tools_screen.dart';

// Kaydırma hassasiyeti ayarı tüm kaydırılabilir ekranlara uygulanır.
class _SensitivityScrollBehavior extends IosScrollBehavior {
  const _SensitivityScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return _SensitivityScrollPhysics(
      parent: super.getScrollPhysics(context),
      multiplier: AppSettings.scrollMul,
    );
  }
}

class _SensitivityScrollPhysics extends ScrollPhysics {
  final double multiplier;
  const _SensitivityScrollPhysics({super.parent, required this.multiplier});

  @override
  ScrollPhysics applyTo(ScrollPhysics? ancestor) => _SensitivityScrollPhysics(
    parent: buildParent(ancestor),
    multiplier: multiplier,
  );

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    return super.applyPhysicsToUserOffset(position, offset) * multiplier;
  }
}

// Alt menü: Ana Sayfa - Araçlar - Dosyalar. Ayarlar ana sayfadaki dişli düğmesinden açılır.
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
        final mode = m == 1 ? ThemeMode.light : (m == 2 ? ThemeMode.dark : ThemeMode.system);
        return MaterialApp(
          title: 'PDF Master',
          debugShowCheckedModeBanner: false,
          scrollBehavior: const _SensitivityScrollBehavior(),
          theme: AppTheme.data(Brightness.light),
          darkTheme: AppTheme.data(Brightness.dark),
          themeMode: mode,
          themeAnimationDuration: const Duration(milliseconds: 350),
          themeAnimationCurve: Curves.easeInOutCubic,
          home: const AppShell(),
        );
      },
    );
  }
}

// Sekme açılınca yumuşakça belirir ve hafifçe yukarı kayar.
class _TabFade extends StatefulWidget {
  final bool active;
  final Widget child;
  const _TabFade({required this.active, required this.child});

  @override
  State<_TabFade> createState() => _TabFadeState();
}

class _TabFadeState extends State<_TabFade> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
    value: widget.active ? 1.0 : 0.0,
  );
  late final Animation<double> _fade = CurvedAnimation(parent: _c, curve: Curves.easeOut);
  late final Animation<Offset> _slide = Tween<Offset>(begin: const Offset(0, 0.03), end: Offset.zero)
      .animate(CurvedAnimation(parent: _c, curve: Curves.easeOutCubic));

  @override
  void didUpdateWidget(covariant _TabFade old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(opacity: _fade, child: SlideTransition(position: _slide, child: widget.child));
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  // 0 ana sayfa, 1 dosyalar, 2 araçlar, 3 ayarlar
  int _index = 0;
  int _version = 0;

  @override
  void initState() {
    super.initState();
    AppSettings.load();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) OpenHandler.start(context);
    });
  }

  Widget _navItem(IconData icon, IconData sel, String label, int tab) {
    final on = _index == tab;
    final color = on ? AppTheme.accent(context) : AppTheme.sub(context);
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (_index == tab) return;
          HapticFeedback.selectionClick();
          setState(() {
            _version++;
            _index = tab;
          });
        },
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              width: on ? 54 : 40,
              height: 30,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(15),
                color: on ? AppTheme.accentSoft(context) : Colors.transparent,
              ),
              child: AnimatedScale(
                scale: on ? 1.12 : 1.0,
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOutBack,
                child: Icon(on ? sel : icon, color: color, size: 23),
              ),
            ),
            const SizedBox(height: 2),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 200),
              style: TextStyle(fontSize: 11, fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: color),
              child: Text(label, maxLines: 1),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bottomBar() {
    final dark = AppTheme.isDark(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: Container(
          height: 66,
          decoration: BoxDecoration(
            color: AppTheme.card(context),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: dark ? AppTheme.line(context) : Colors.white, width: 1.2),
            boxShadow: dark
                ? null
                : const [BoxShadow(color: Color(0x40402E96), blurRadius: 30, offset: Offset(0, 10), spreadRadius: -12)],
          ),
          child: Row(
            children: [
              _navItem(Icons.home_outlined, Icons.home_rounded, 'Ana Sayfa', 0),
              _navItem(Icons.folder_outlined, Icons.folder_rounded, 'Dosyalar', 1),
              _navItem(Icons.grid_view_outlined, Icons.grid_view_rounded, 'Araçlar', 2),
              _navItem(Icons.settings_outlined, Icons.settings_rounded, 'Ayarlar', 3),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppTheme.bg(context),
        body: SafeArea(
          bottom: false,
          child: IndexedStack(
            index: _index,
            children: [
              _TabFade(
                active: _index == 0,
                child: HomeDash(
                  key: ValueKey('h$_version'),
                  onTools: () => setState(() => _index = 2),
                  onFiles: () => setState(() => _index = 1),
                  onSettings: () => setState(() => _index = 3),
                  onDone: () {
                    if (mounted) setState(() => _version++);
                  },
                ),
              ),
              _TabFade(active: _index == 1, child: FilesScreen(key: ValueKey('f$_version'))),
              _TabFade(active: _index == 2, child: const ToolsScreen()),
              _TabFade(active: _index == 3, child: const SettingsPage()),
            ],
          ),
        ),
        bottomNavigationBar: _bottomBar(),
      ),
    );
  }
}
