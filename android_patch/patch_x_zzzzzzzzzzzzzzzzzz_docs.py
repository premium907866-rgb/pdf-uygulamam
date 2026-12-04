# Belge studyosu cilasi. Tolerant: eksik adim varsa dosya degismez.
import os
import sys

P = os.path.join(sys.argv[1], 'doc_pro.dart')

SHEET = r'''      final t = await showModalBottomSheet<_Tpl>(
        context: context,
        isDismissible: false,
        enableDrag: false,
        isScrollControlled: true,
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Şablon seç',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppTheme.text(ctx))),
                const SizedBox(height: 4),
                Text('Boş bir belgeyle de başlayabilirsin.',
                    style: TextStyle(color: AppTheme.sub(ctx))),
                const SizedBox(height: 14),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.95,
                  children: [
                    for (var i = 0; i < _templates.length; i++)
                      TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: 1),
                        duration: Duration(milliseconds: 300 + i * 60),
                        curve: Curves.easeOutBack,
                        builder: (c, v, ch) => Opacity(
                          opacity: v.clamp(0.0, 1.0).toDouble(),
                          child: Transform.scale(scale: 0.85 + 0.15 * v, child: ch),
                        ),
                        child: GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            Navigator.pop(ctx, _templates[i]);
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: AppTheme.card(ctx),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AppTheme.line(ctx)),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 46,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    color: AppTheme.accentSoft(ctx),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(_templates[i].icon, color: AppTheme.accent(ctx)),
                                ),
                                const SizedBox(height: 8),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 6),
                                  child: Text(
                                    _templates[i].name,
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.text2(ctx),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
'''

try:
    s = open(P, encoding='utf-8').read()
    oks = []

    def rep(old, new, label):
        global s
        if s.count(old) != 1:
            print('belge: bulunamadi ->', label)
            oks.append(False)
            return
        s = s.replace(old, new)
        oks.append(True)

    a = '      final t = await showDialog<_Tpl>('
    b = '      final tpl = t ?? _templates.first;'
    if s.count(a) == 1 and s.count(b) == 1 and s.find(a) < s.find(b):
        i = s.find(a)
        j = s.find(b)
        s = s[:i] + SHEET + s[j:]
        oks.append(True)
    else:
        print('belge: sablon bulunamadi')
        oks.append(False)

    rep('          Material(\n            color: Theme.of(context).colorScheme.surfaceContainer,\n            child: SafeArea(\n              top: false,\n              child: Column(',
        '          Material(\n            color: AppTheme.card(context),\n            elevation: 12,\n            shadowColor: const Color(0x66402E96),\n            shape: const RoundedRectangleBorder(\n              borderRadius: BorderRadius.vertical(top: Radius.circular(26)),\n            ),\n            clipBehavior: Clip.antiAlias,\n            child: SafeArea(\n              top: false,\n              child: Column(', 'alt panel')
    rep('icon: Icon(i, size: 22, color: on ? Theme.of(context).colorScheme.primary : Colors.white),',
        'icon: Icon(i, size: 22, color: on ? AppTheme.accent(context) : AppTheme.text2(context)),', 'bicim dugmesi')
    rep('icon: Icon(Icons.format_color_text, size: 22, color: b.color ?? Colors.white),',
        'icon: Icon(Icons.format_color_text, size: 22, color: b.color ?? AppTheme.text2(context)),', 'renk dugmesi')
    rep('color: _focus == i ? Colors.white.withValues(alpha: 0.10) : null,',
        'color: _focus == i ? AppTheme.accentSoft(context) : AppTheme.card(context),', 'blok')
    rep('decoration: BoxDecoration(border: Border.all(color: Colors.white24), color: r == 0 ? Colors.white10 : null),',
        'decoration: BoxDecoration(border: Border.all(color: AppTheme.line(context)), color: r == 0 ? AppTheme.accentSoft(context) : null),', 'tablo')
    rep("import 'color_palette.dart' show showColorPalette;",
        "import 'package:flutter/services.dart' show HapticFeedback;\nimport 'app_theme.dart';\nimport 'color_palette.dart' show showColorPalette;", 'import')

    if all(oks) and len(oks) == 7:
        open(P, 'w', encoding='utf-8').write(s)
        print('belge: tamam')
    else:
        print('belge: eksik adim, dosya degismedi')
except Exception as e:
    print('belge atlandi:', e)
