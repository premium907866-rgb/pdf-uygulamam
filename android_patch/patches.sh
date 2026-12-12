#!/bin/bash
# Tek seferlik: geri tusuyla cikinca sekme kapanmasin (Chrome gibi); iki PDF birlikte acik kalabilsin.
python3 - <<'PYEOF'
import os
B = os.environ.get('BV', 'build_proj/lib/big_viewer.dart')
if not os.path.exists(B):
    print('YOK')
    raise SystemExit
t = open(B, encoding='utf-8').read()
A1 = "    if (!_tabSwitching) PdfTabs.removeLater(widget.file.path);\n"
A2 = "    if (rest.isEmpty) {\n      Navigator.pop(context);\n"
if t.count(A1) != 1 or t.count(A2) != 1:
    print('BULUNAMADI', t.count(A1), t.count(A2))
    raise SystemExit
t = t.replace(A1, "    // Sekme, kullanici kapatana kadar acik kalir.\n", 1)
t = t.replace(A2, "    if (rest.isEmpty) {\n      PdfTabs.remove(t.path);\n      Navigator.pop(context);\n", 1)
open(B, 'w', encoding='utf-8').write(t)
print('sekmeler kalici')
PYEOF
