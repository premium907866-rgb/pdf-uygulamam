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

  Widget _navItem(IconData icon, IconData sel, String label, {int? tab, VoidCallback? onTap}) {
    final on = tab != null && _index == tab;
    final color = on ? AppTheme.accent(context) : AppTheme.sub(context);
    return Expanded(
      child: InkWell(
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
            Icon(on ? sel : icon, color: color, size: 25),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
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

  Widget _bottomBar() {
    final accent = AppTheme.accent(context);
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        border: Border(top: BorderSide(color: AppTheme.line(context))),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              Row(
                children: [
                  _navItem(Icons.home_outlined, Icons.home_rounded, 'Ana Sayfa', tab: 0),
                  _navItem(Icons.folder_outlined, Icons.folder_rounded, 'Dosyalar', tab: 1),
                  const SizedBox(width: 76),
                  _navItem(Icons.grid_view_outlined, Icons.grid_view_rounded, 'Araçlar', tab: 2),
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
              Positioned(
                top: -22,
                child: GestureDetector(
                  onTap: () async {
                    await CreateHub.show(context);
                    if (mounted) setState(() => _homeVersion++);
                  },
                  child: Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent,
                      border: Border.all(color: AppTheme.bg(context), width: 4),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: 0.40),
                          blurRadius: 14,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Icon(Icons.add_rounded, size: 34, color: AppTheme.onAccent(context)),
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
        bottomNavigationBar: _bottomBar(),
      ),
    );
  }
}
