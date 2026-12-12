#!/bin/bash
# Tek seferlik: "Diger Araclar" sayfasinda yalnizca isaretleme araclari kalir (belge islemleri 3 nokta menusunde).
python3 - <<'PYEOF'
import os, re
P = os.environ.get('PM', 'build_proj/lib/pen_more_sheet.dart')
B = os.environ.get('BV', 'build_proj/lib/big_viewer.dart')
if not (os.path.exists(P) and os.path.exists(B)):
    print('YOK')
    raise SystemExit
p = open(P, encoding='utf-8').read()
b = open(B, encoding='utf-8').read()
if '_hidden' in p:
    print('ZATEN UYGULANMIS')
    raise SystemExit
A1 = "typedef PenAct = (String, IconData, String, VoidCallback);\n"
A2 = "                for (final k in _order) _cell(k),\n"
R3 = re.compile(r"Text\('Di.er Ara.lar', style")
R4 = re.compile(r"'..kartma ve Damga'")
if p.count(A1) != 1 or p.count(A2) != 1 or len(R3.findall(p)) != 1 or len(R4.findall(b)) != 1:
    print('BULUNAMADI')
    raise SystemExit
N1 = A1 + (
    "\n// Belge/sayfa/disa aktarma islemleri 3 nokta menusunde; burada yalnizca isaretleme araclari gorunur.\n"
    "const Set<String> _hidden = {\n"
    "  'studio', 'imgplace', 'search', 'jump', 'marks', 'notes', 'form', 'crop', 'rotate', 'delete',\n"
    "  'compress', 'word', 'print', 'saveas', 'share', 'addpage', 'pdfinfo', 'toimg', 'zoomwin', 'newtab',\n"
    "};\n"
)
N2 = "                for (final k in _order)\n                  if (!_hidden.contains(k)) _cell(k),\n"
p = p.replace(A1, N1, 1).replace(A2, N2, 1)
p = R3.sub(lambda m: "Text('\\u0130\\u015faretleme Ara\\u00e7lar\\u0131', style", p, count=1)
b = R4.sub(lambda m: "'\\u00c7\\u0131kartma'", b, count=1)
open(P, 'w', encoding='utf-8').write(p)
open(B, 'w', encoding='utf-8').write(b)
print('isaretleme araclari sadelestirildi')
PYEOF
