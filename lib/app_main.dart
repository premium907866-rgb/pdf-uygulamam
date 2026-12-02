import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'app_theme.dart';
import 'files_screen.dart';
import 'home_hero.dart';
import 'open_handler.dart';
import 'settings_page.dart';
import 'tools_screen.dart';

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
          theme: AppTheme.data(Brightness.light),
          darkTheme: AppTheme.data(Brightness.dark),
          themeMode: mode,
          home: const AppShell(),
        );
      },
    );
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
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          setState(() {
            if (_index != tab) _version++;
            _index = tab;
          });
        },
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 46,
              height: 30,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(15),
                color: on ? AppTheme.accentSoft(context) : Colors.transparent,
              ),
              child: Icon(on ? sel : icon, color: color, size: 23),
            ),
            const SizedBox(height: 2),
            Text(label, maxLines: 1, style: TextStyle(fontSize: 11, fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: color)),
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
              _navItem(Icons.grid_view_outlined, Icons.grid_view_rounded, 'Araçlar', 2),
              _navItem(Icons.folder_outlined, Icons.folder_rounded, 'Dosyalar', 1),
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
              HomeDash(
                key: ValueKey('h$_version'),
                onTools: () => setState(() => _index = 2),
                onFiles: () => setState(() => _index = 1),
                onSettings: () => setState(() => _index = 3),
                onDone: () {
                  if (mounted) setState(() => _version++);
                },
              ),
              FilesScreen(key: ValueKey('f$_version')),
              const ToolsScreen(),
              const SettingsPage(),
            ],
          ),
        ),
        bottomNavigationBar: _bottomBar(),
      ),
    );
  }
}
