import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'app_theme.dart';
import 'design.dart';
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
        title: 'PDF Master',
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
    final color = AppTheme.text(context);
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _go(tab),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(on ? sel : icon, color: color, size: 24),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: color),
            ),
          ],
        ),
      ),
    );
  }

  Widget _newButton() {
    return GestureDetector(
      onLongPress: _createImport,
      child: FloatingActionButton.extended(
        heroTag: 'yeni',
        onPressed: _create,
        backgroundColor: AppTheme.blue,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Yeni', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
    );
  }

  Widget _bottomBar() {
    return Container(
      decoration: BoxDecoration(
        color: Ds.surface(context),
        border: Border(top: BorderSide(color: Ds.hair(context))),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 72,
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
      child: PopScope(
        canPop: _index == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _index = 0);
        },
        child: Scaffold(
          backgroundColor: Ds.surface(context),
          body: IndexedStack(
            index: _index,
            children: [
              _TabFade(
                active: _index == 0,
                child: HomeDash(
                  key: ValueKey('h$_version'),
                  onFiles: () => _go(1),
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
          // Yuva hep dolu: Scaffold'un buyutup dondurme animasyonu calismaz, dugme yerinde belirir/kaybolur.
          floatingActionButton: AnimatedSwitcher(
            duration: const Duration(milliseconds: 150),
            child: _index < 2 ? _newButton() : const SizedBox.shrink(),
          ),
          bottomNavigationBar: _bottomBar(),
        ),
      ),
    );
  }
}
