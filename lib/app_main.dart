import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'app_theme.dart';
import 'create_hub.dart';
import 'files_screen.dart';
import 'main.dart' show pdfMessengerKey, pdfNavKey;
import 'home_hero.dart';
import 'open_handler.dart';
import 'settings_page.dart';
import 'tools_screen.dart';

// Alt menü: Ana Sayfa - Dosyalar - (+) - Araçlar - Ayarlar.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PdfMasterShellApp());
}

class PdfMasterShellApp extends StatefulWidget {
  const PdfMasterShellApp({super.key});

  @override
  State<PdfMasterShellApp> createState() => _PdfMasterShellAppState();
}

class _PdfMasterShellAppState extends State<PdfMasterShellApp> {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    AppSettings.load().whenComplete(() {
      if (mounted) setState(() => _ready = true);
    });
  }

  ThemeMode _mode(int v) => v == 1 ? ThemeMode.dark : (v == 2 ? ThemeMode.system : ThemeMode.light);

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const ColoredBox(color: Color(0xFFFFFFFF));
    }
    return ValueListenableBuilder<int>(
      valueListenable: AppSettings.themeMode,
      builder: (_, mode, __) => MaterialApp(
        title: 'Paperline',
        debugShowCheckedModeBanner: false,
        scrollBehavior: const IosScrollBehavior(),
        scaffoldMessengerKey: pdfMessengerKey,
        navigatorKey: pdfNavKey,
        theme: AppTheme.data(Brightness.light),
        darkTheme: AppTheme.data(Brightness.dark),
        themeMode: _mode(mode),
        home: const AppShell(),
      ),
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
    duration: const Duration(milliseconds: 300),
    value: widget.active ? 1.0 : 0.0,
  );
  late final Animation<double> _fade = CurvedAnimation(parent: _c, curve: Curves.easeOut);
  late final Animation<Offset> _slide = Tween<Offset>(begin: const Offset(0, 0.025), end: Offset.zero)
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) OpenHandler.start(context);
    });
  }

  void _go(int tab) {
    if (_index == tab) return;
    HapticFeedback.selectionClick();
    setState(() {
      _version++;
      _index = tab;
    });
  }

  Future<void> _create() async {
    HapticFeedback.mediumImpact();
    await CreateHub.show(context);
    if (mounted) setState(() => _version++);
  }

  Future<void> _createImport() async {
    HapticFeedback.mediumImpact();
    await CreateHub.show(context, initial: '_import');
    if (mounted) setState(() => _version++);
  }

  Widget _navItem(IconData icon, IconData sel, String label, int tab) {
    final on = _index == tab;
    final accent = AppTheme.accent(context);
    final off = AppTheme.sub(context);
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _go(tab),
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: on ? AppTheme.accentSoft(context) : Colors.transparent,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(on ? sel : icon, color: on ? accent : off, size: 26),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                    color: on ? accent : off,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _addNav() {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _create,
        onLongPress: _createImport,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Transform.translate(
              offset: const Offset(0, -10),
              child: Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: AppTheme.blue,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: AppTheme.blue.withValues(alpha: 0.38), blurRadius: 14, offset: const Offset(0, 5))],
                ),
                child: const Icon(Icons.add_rounded, color: Colors.white, size: 32),
              ),
            ),
            Transform.translate(
              offset: const Offset(0, -10),
              child: Text('Yeni', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppTheme.accent(context))),
            ),
          ],
        ),
      ),
    );
  }

  Widget _plusButton() {
    return SizedBox(
      width: 76,
      child: Center(
        child: Transform.translate(
          offset: const Offset(0, -16),
          child: GestureDetector(
            onTap: _create,
            onLongPress: _createImport,
            child: Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                color: AppTheme.blue,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: AppTheme.blue.withValues(alpha: 0.38), blurRadius: 16, offset: const Offset(0, 6)),
                ],
              ),
              child: const Icon(Icons.add_rounded, color: Colors.white, size: 34),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bottomBar() {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        border: Border(top: BorderSide(color: AppTheme.line(context))),
        boxShadow: AppTheme.isDark(context) ? null : const [BoxShadow(color: Color(0x1017254A), blurRadius: 20, offset: Offset(0, -4))],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 72,
          child: Row(
            children: [
              _navItem(Icons.home_outlined, Icons.home_rounded, 'Ana Sayfa', 0),
              _navItem(Icons.folder_outlined, Icons.folder_rounded, 'Dosyalar', 1),
              _addNav(),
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
      child: PopScope(
        canPop: _index == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _index = 0);
        },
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
                    onTools: () => _go(2),
                    onFiles: () => _go(1),
                    onSettings: () {},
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
      ),
    );
  }
}
