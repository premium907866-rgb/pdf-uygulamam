# Tema: ana sekmelerde (Ana Sayfa, Dosyalar, Araclar, Ayarlar) mor gecisli arka plan + isik parlamasi. PDF sayfalarina dokunmaz. Tolerant.
import os
import sys

L = sys.argv[1]

try:
    P = os.path.join(L, 'app_main.dart')
    s = open(P, encoding='utf-8').read()
    assert 'class _Backdrop' not in s
    a1 = "        body: SafeArea(\n          bottom: false,\n          child: IndexedStack("
    a2 = "          ),\n        ),\n        bottomNavigationBar: _bottomBar(),"
    assert s.count(a1) == 1, 'govde bulunamadi'
    assert s.count(a2) == 1, 'govde sonu bulunamadi'
    s = s.replace(a1, "        body: _Backdrop(child: SafeArea(\n          bottom: false,\n          child: IndexedStack(")
    s = s.replace(a2, "          ),\n        )),\n        bottomNavigationBar: _bottomBar(),")
    s += '''

class _Backdrop extends StatelessWidget {
  final Widget child;
  const _Backdrop({required this.child});

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    final accent = AppTheme.accent(context);
    final base = Theme.of(context);
    return Theme(
      data: base.copyWith(
        scaffoldBackgroundColor: Colors.transparent,
        appBarTheme: base.appBarTheme.copyWith(backgroundColor: Colors.transparent),
      ),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark
                ? const [Color(0xFF2B2370), Color(0xFF17132F), Color(0xFF0F0D1F)]
                : const [Color(0xFFE6DEFF), Color(0xFFF1EDFF), Color(0xFFF4F2FD)],
            stops: const [0.0, 0.42, 1.0],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              top: -90,
              right: -70,
              child: IgnorePointer(
                child: Container(
                  width: 280,
                  height: 280,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [accent.withValues(alpha: dark ? 0.32 : 0.22), accent.withValues(alpha: 0)],
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(child: child),
          ],
        ),
      ),
    );
  }
}
'''
    open(P, 'w', encoding='utf-8').write(s)
    print('tema: gecisli arka plan eklendi')
except Exception as e:
    print('tema arka plani atlandi:', e)

try:
    P = os.path.join(L, 'settings_page.dart')
    s = open(P, encoding='utf-8').read()
    old = 'backgroundColor: AppTheme.bg(context),'
    if s.count(old) == 1:
        s = s.replace(old, 'backgroundColor: Colors.transparent,')
        open(P, 'w', encoding='utf-8').write(s)
        print('tema: ayarlar seffaf')
except Exception as e:
    print('tema ayarlar atlandi:', e)
