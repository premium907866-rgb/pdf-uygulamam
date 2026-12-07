import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'app_theme.dart';
import 'files_screen.dart';
import 'main.dart' show pdfMessengerKey, pdfNavKey;
import 'home_hero.dart';
import 'open_handler.dart';
import 'settings_page.dart';
import 'tools_screen.dart';

// Alt menü: Ana Sayfa - Dosyalar - Araçlar - Ayarlar.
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
      scrollBehavior: const IosScrollBehavior(),
      scaffoldMessengerKey: pdfMessengerKey,
      navigatorKey: pdfNavKey,
      theme: AppTheme.data(Brightness.dark),
      themeMode: ThemeMode.dark,
      home: const AppShell(),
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
    return Expanded(
      flex: on ? 2 : 1,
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
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: on ? AppTheme.accent(context) : Colors.transparent,
            borderRadius: BorderRadius.circular(26),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(on ? sel : icon, color: on ? Colors.white : const Color(0xFF9AA0AB), size: 24),
              if (on) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _bottomBar() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Container(
          height: 66,
          decoration: BoxDecoration(
            color: AppTheme.card(context),
            border: Border.all(color: AppTheme.line(context)),
            borderRadius: BorderRadius.circular(33),
            boxShadow: const [
              BoxShadow(color: Color(0x33000000), blurRadius: 24, offset: Offset(0, 10)),
            ],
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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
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
      ),
    );
  }
}
