# Cilalama: hero resmi suzulur, arac gruplari yumusak acilir, okuma ekrani cizim cubugu yuzen ve yumusak. Her adim bagimsiz ve tolerant.
import os
import re
import sys

L = sys.argv[1]


def rd(n):
    return open(os.path.join(L, n), encoding='utf-8').read()


def wr(n, s):
    open(os.path.join(L, n), 'w', encoding='utf-8').write(s)


def rep1(s, old, new, label):
    if s.count(old) != 1:
        print('cila: bulunamadi ->', label)
        return s, False
    print('cila: tamam ->', label)
    return s.replace(old, new), True


# ---- 1) Ana sayfa hero resmi: yumusak suzulme ----
try:
    s = rd('home_hero.dart')
    s, a = rep1(s, "  Widget _art(BuildContext context) {\n    return SizedBox(\n      width: 128,",
                "  Widget _art(BuildContext context) {\n    return Float(child: SizedBox(\n      width: 128,", 'hero resmi (bas)')
    s, b = rep1(s, "        ],\n      ),\n    );\n  }\n\n  Widget _hero(BuildContext context) {",
                "        ],\n      ),\n    ));\n  }\n\n  Widget _hero(BuildContext context) {", 'hero resmi (son)')
    if a and b:
        wr('home_hero.dart', s)
except Exception as e:
    print('cila hero atlandi:', e)

# ---- 2) Arac Merkezi: grup acilip kapanirken yumusak boyut animasyonu ----
try:
    s = rd('tools_hub.dart')
    old = ("            GridView.count(\n"
           "              crossAxisCount: 4,\n"
           "              shrinkWrap: true,\n"
           "              physics: const NeverScrollableScrollPhysics(),\n"
           "              mainAxisSpacing: 8,\n"
           "              crossAxisSpacing: 8,\n"
           "              childAspectRatio: 0.82,\n"
           "              children: [for (final t in shown) _toolBtn(t)],\n"
           "            ),\n")
    new = ("            AnimatedSize(\n"
           "              duration: const Duration(milliseconds: 300),\n"
           "              curve: Curves.easeOutCubic,\n"
           "              alignment: Alignment.topCenter,\n"
           "              child: GridView.count(\n"
           "                crossAxisCount: 4,\n"
           "                shrinkWrap: true,\n"
           "                physics: const NeverScrollableScrollPhysics(),\n"
           "                mainAxisSpacing: 8,\n"
           "                crossAxisSpacing: 8,\n"
           "                childAspectRatio: 0.82,\n"
           "                children: [for (final t in shown) _toolBtn(t)],\n"
           "              ),\n"
           "            ),\n")
    s, ok = rep1(s, old, new, 'arac grubu animasyonu')
    if ok:
        wr('tools_hub.dart', s)
except Exception as e:
    print('cila arac merkezi atlandi:', e)

# ---- 3) Okuma ekrani: cizim cubugu ----
try:
    s = rd('big_viewer.dart')
    n = 0

    # 3a) arac dugmesi: yuvarlak secim, yay animasyonu, titresim
    pat = re.compile(
        r"final cs = Theme\.of\(context\)\.colorScheme;\s*final col = tap == null \? cs\.onSurface\.withValues\(alpha: 0\.3\) : \(on \? cs\.primary : cs\.onSurface\);\s*return InkWell\(.*?\n  \}\n\n  Widget _sizeChip\(",
        re.S,
    )
    m = pat.search(s)
    if m:
        body = (
            "final accent = AppTheme.accent(context);\n"
            "    final col = tap == null\n"
            "        ? AppTheme.sub(context).withValues(alpha: 0.4)\n"
            "        : (on ? accent : AppTheme.text2(context));\n"
            "    return GestureDetector(\n"
            "      behavior: HitTestBehavior.opaque,\n"
            "      onTap: tap == null\n"
            "          ? null\n"
            "          : () {\n"
            "              HapticFeedback.selectionClick();\n"
            "              tap();\n"
            "            },\n"
            "      child: AnimatedContainer(\n"
            "        duration: const Duration(milliseconds: 200),\n"
            "        curve: Curves.easeOutCubic,\n"
            "        margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 5),\n"
            "        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 3),\n"
            "        decoration: BoxDecoration(\n"
            "          borderRadius: BorderRadius.circular(16),\n"
            "          color: on ? AppTheme.accentSoft(context) : Colors.transparent,\n"
            "        ),\n"
            "        child: Column(\n"
            "          mainAxisAlignment: MainAxisAlignment.center,\n"
            "          children: [\n"
            "            AnimatedScale(\n"
            "              scale: on ? 1.12 : 1.0,\n"
            "              duration: const Duration(milliseconds: 260),\n"
            "              curve: Curves.easeOutBack,\n"
            "              child: iconWidget ?? Icon(icon, size: 22, color: col),\n"
            "            ),\n"
            "            Text(\n"
            "              label,\n"
            "              maxLines: 1,\n"
            "              softWrap: false,\n"
            "              style: TextStyle(\n"
            "                fontSize: 10.5,\n"
            "                color: col,\n"
            "                fontWeight: on ? FontWeight.w800 : FontWeight.w600,\n"
            "              ),\n"
            "            ),\n"
            "          ],\n"
            "        ),\n"
            "      ),\n"
            "    );\n"
            "  }\n\n  Widget _sizeChip("
        )
        s = s[:m.start()] + body + s[m.end():]
        n += 1
        print('cila: cizim dugmeleri tamam')
    else:
        print('cila: cizim dugmesi bulunamadi')

    # 3b) cizim cubugu: yuzen yumusak kart, alttan kayarak gelir
    old = ("    return Material(\n"
           "      color: cs.surfaceContainer.withValues(alpha: 0.97),\n"
           "      child: SafeArea(\n"
           "        top: false,\n"
           "        child: Column(\n"
           "          mainAxisSize: MainAxisSize.min,")
    new = ("    return TweenAnimationBuilder<double>(\n"
           "      tween: Tween<double>(begin: 0, end: 1),\n"
           "      duration: const Duration(milliseconds: 380),\n"
           "      curve: Curves.easeOutCubic,\n"
           "      builder: (context, v, child) => Opacity(\n"
           "        opacity: v,\n"
           "        child: Transform.translate(offset: Offset(0, 28 * (1 - v)), child: child),\n"
           "      ),\n"
           "      child: Padding(\n"
           "      padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),\n"
           "      child: Material(\n"
           "      color: AppTheme.card(context).withValues(alpha: 0.98),\n"
           "      elevation: 10,\n"
           "      shadowColor: const Color(0x66402E96),\n"
           "      shape: RoundedRectangleBorder(\n"
           "        borderRadius: BorderRadius.circular(26),\n"
           "        side: BorderSide(color: AppTheme.line(context)),\n"
           "      ),\n"
           "      clipBehavior: Clip.antiAlias,\n"
           "      child: SafeArea(\n"
           "        top: false,\n"
           "        child: Column(\n"
           "          mainAxisSize: MainAxisSize.min,")
    tail_old = "      ),\n    );\n  }\n\n  Future<void> _confirmLeave() async {"
    tail_new = "      ),\n    )));\n  }\n\n  Future<void> _confirmLeave() async {"
    if s.count(old) == 1 and s.count(tail_old) == 1:
        s = s.replace(old, new).replace(tail_old, tail_new)
        n += 1
        print('cila: cizim cubugu yuzen kart')
    else:
        print('cila: cizim cubugu bulunamadi')

    # 3c) ust cubuk: yumusak kart, alt koseler yuvarlak
    old = ("    return Material(\n"
           "      color: Theme.of(context).colorScheme.surfaceContainer.withValues(alpha: 0.96),\n"
           "      child: SafeArea(\n"
           "        bottom: false,\n"
           "        child: SizedBox(\n"
           "          height: 56,")
    new = ("    return Material(\n"
           "      color: AppTheme.card(context).withValues(alpha: 0.97),\n"
           "      elevation: 6,\n"
           "      shadowColor: const Color(0x55402E96),\n"
           "      shape: const RoundedRectangleBorder(\n"
           "        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),\n"
           "      ),\n"
           "      clipBehavior: Clip.antiAlias,\n"
           "      child: SafeArea(\n"
           "        bottom: false,\n"
           "        child: SizedBox(\n"
           "          height: 56,")
    if s.count(old) == 1:
        s = s.replace(old, new)
        n += 1
        print('cila: ust cubuk tamam')
    else:
        print('cila: ust cubuk bulunamadi')

    # 3d) renk noktalari: secili olan buyur, halka rengi temaya uyar
    old = ("child: Container(\n"
           "                          width: 28,\n"
           "                          height: 28,\n"
           "                          margin: const EdgeInsets.fromLTRB(0, 8, 8, 8),")
    new = ("child: AnimatedContainer(\n"
           "                          duration: const Duration(milliseconds: 200),\n"
           "                          curve: Curves.easeOutBack,\n"
           "                          width: c == cur ? 32 : 28,\n"
           "                          height: c == cur ? 32 : 28,\n"
           "                          margin: EdgeInsets.fromLTRB(0, c == cur ? 6 : 8, 8, c == cur ? 6 : 8),")
    if s.count(old) == 1:
        s = s.replace(old, new)
        n += 1
        print('cila: renk noktalari animasyonlu')
    else:
        print('cila: renk noktalari bulunamadi')
    old = "color: c == cur ? Colors.white : Colors.white24,"
    if s.count(old) == 1:
        s = s.replace(old, "color: c == cur ? AppTheme.text(context) : AppTheme.line(context),")
        n += 1

    if n:
        if "import 'app_theme.dart';" not in s:
            s = "import 'app_theme.dart';\n" + s
        if "package:flutter/services.dart" not in s:
            s = "import 'package:flutter/services.dart';\n" + s
        wr('big_viewer.dart', s)
except Exception as e:
    print('cila okuma ekrani atlandi:', e)
