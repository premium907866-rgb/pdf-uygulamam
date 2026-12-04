# Slayt editoru cilasi. Tolerant: eksik adim varsa dosya degismez.
import os
import sys

P = os.path.join(sys.argv[1], 'slide_editor.dart')

TB = r'''  Widget _tb(IconData i, String t, VoidCallback? f, {bool on = false}) {
    final col = f == null
        ? AppTheme.sub(context).withValues(alpha: 0.4)
        : (on ? AppTheme.accent(context) : AppTheme.text2(context));
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: f == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              f();
            },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: on ? AppTheme.accentSoft(context) : Colors.transparent,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(
              scale: on ? 1.12 : 1.0,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutBack,
              child: Icon(i, size: 22, color: col),
            ),
            Text(
              t,
              style: TextStyle(
                fontSize: 10.5,
                color: col,
                fontWeight: on ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }'''

try:
    s = open(P, encoding='utf-8').read()
    oks = []

    def rep(old, new, label):
        global s
        if s.count(old) != 1:
            print('slayt: bulunamadi ->', label)
            oks.append(False)
            return
        s = s.replace(old, new)
        oks.append(True)

    a = '  Widget _tb(IconData i, String t, VoidCallback? f, {bool on = false}) {'
    b = '\n  }\n\n  @override\n  Widget build(BuildContext context) {\n    final e = _e;'
    if s.count(a) == 1 and s.count(b) == 1 and s.find(a) < s.find(b):
        i = s.find(a)
        j = s.find(b)
        s = s[:i] + TB + s[j + len('\n  }'):] if False else s[:i] + TB + s[j + 4:]
        oks.append(True)
    else:
        print('slayt: _tb bulunamadi')
        oks.append(False)

    rep('          Material(\n            color: Theme.of(context).colorScheme.surfaceContainer,\n            child: SafeArea(\n              top: false,\n              child: SizedBox(\n                height: 60,',
        '          Material(\n            color: AppTheme.card(context),\n            elevation: 12,\n            shadowColor: const Color(0x66402E96),\n            shape: const RoundedRectangleBorder(\n              borderRadius: BorderRadius.vertical(top: Radius.circular(26)),\n            ),\n            clipBehavior: Clip.antiAlias,\n            child: SafeArea(\n              top: false,\n              child: SizedBox(\n                height: 64,', 'alt panel')
    rep("                    child: Container(\n                      width: 108,\n                      margin: const EdgeInsets.all(5),\n                      decoration: BoxDecoration(border: Border.all(color: i == _cur ? const Color(0xFF1E88E5) : Colors.white24, width: i == _cur ? 2.5 : 1)),\n                      child: IgnorePointer(child: SlideView(_slides[i])),\n                    ),",
        "                    child: AnimatedContainer(\n                      duration: const Duration(milliseconds: 240),\n                      curve: Curves.easeOutCubic,\n                      width: 108,\n                      margin: EdgeInsets.symmetric(horizontal: 5, vertical: i == _cur ? 2 : 7),\n                      decoration: BoxDecoration(\n                        borderRadius: BorderRadius.circular(10),\n                        border: Border.all(\n                          color: i == _cur ? AppTheme.accent(context) : AppTheme.line(context),\n                          width: i == _cur ? 2.5 : 1,\n                        ),\n                      ),\n                      clipBehavior: Clip.antiAlias,\n                      child: IgnorePointer(child: SlideView(_slides[i])),\n                    ),", 'serit')
    rep('child: Container(decoration: BoxDecoration(border: Border.all(color: const Color(0xFF1E88E5), width: 2))),',
        'child: Container(decoration: BoxDecoration(border: Border.all(color: AppTheme.accent(context), width: 2))),', 'secim')
    rep("import 'color_palette.dart' show showColorPalette;", "import 'app_theme.dart';\nimport 'color_palette.dart' show showColorPalette;", 'import')

    if all(oks) and len(oks) == 5:
        open(P, 'w', encoding='utf-8').write(s)
        print('slayt: tamam')
    else:
        print('slayt: eksik adim, dosya degismedi')
except Exception as e:
    print('slayt atlandi:', e)
