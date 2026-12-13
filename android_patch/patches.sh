#!/bin/bash
# GoodNotes kalem paneli: kalem turu, kalinlik, renk, kayitli kalemler; silgi boyutu + tum cizgi / sadece fosforlu.
python3 - <<'PYEOF'
import os
T = os.environ.get('PT', 'build_proj/lib/pdf_pen_toolbar.dart')
P = os.environ.get('NP', 'android_patch/parts/new_panels.dart')
if not (os.path.exists(T) and os.path.exists(P)):
    print('YOK')
    raise SystemExit
t = open(T, encoding='utf-8').read()
n = open(P, encoding='utf-8').read()
if '_label(' in t:
    print('ZATEN UYGULANMIS')
    raise SystemExit
S = "  Widget _eraserPanel() {\n"
E = "  Widget _toggle(IconData icon, String label, bool on, VoidCallback onTap) {\n"
M = "      (w) => _btn(w, Icons.more_horiz_rounded, 'Diğer', active: false),\n"
F1 = "if (_favs.length >= 8) {"
F2 = "const SnackBar(content: Text('En fazla 8 favori kalem.'))"
for k in (S, E, M, F1, F2):
    if t.count(k) != 1:
        print('BULUNAMADI', repr(k[:40]))
        raise SystemExit
if t.index(S) > t.index(E):
    print('BULUNAMADI sira')
    raise SystemExit
i = t.index(S)
j = t.index(E)
t = t[:i] + n + t[j:]
t = t.replace(M, "      (w) => _plain(w, Icons.unfold_less_rounded, 'Küçült', () => setState(() {\n            collapsed = true;\n            settingsOpen = false;\n          })),\n" + M, 1)
t = t.replace(F1, "if (_favs.length >= 3) {", 1)
t = t.replace(F2, "const SnackBar(content: Text('En fazla 3 kayıtlı kalem.'))", 1)
open(T, 'w', encoding='utf-8').write(t)
print('kalem paneli yenilendi')
PYEOF
