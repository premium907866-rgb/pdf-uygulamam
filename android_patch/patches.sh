#!/bin/bash
# Tek seferlik: PDF menusune "Yeni sekmede ac" eklenir.
python3 - <<'PYEOF'
import os
B = os.environ.get('BV', 'build_proj/lib/big_viewer.dart')
if not os.path.exists(B):
    print('YOK')
    raise SystemExit
t = open(B, encoding='utf-8').read()
if "'newtab'" in t:
    print('ZATEN UYGULANMIS')
    raise SystemExit
A1 = "'editink', 'pdfinfo']"
N1 = "'editink', 'pdfinfo', 'newtab']"
A2 = "        ('pdfinfo', Icons.info_outline_rounded, 'PDF Bilgisi ve Temizleme', () => _menu('pdfinfo')),\n"
N2 = A2 + "        ('newtab', Icons.tab_rounded, 'Yeni sekmede a\\u00e7', () => _addTab()),\n"
if t.count(A1) != 1 or t.count(A2) != 1:
    print('BULUNAMADI')
else:
    t = t.replace(A1, N1, 1).replace(A2, N2, 1)
    open(B, 'w', encoding='utf-8').write(t)
    print('yeni sekme menuye eklendi')
PYEOF
