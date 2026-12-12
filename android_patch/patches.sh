#!/bin/bash
# Tek seferlik: silinen dosyalar Cop Kutusu'na gider (30 gun), Dosyalar menusunden acilir.
python3 - <<'PYEOF'
import os
F = os.environ.get('FS', 'build_proj/lib/files_screen.dart')
if not os.path.exists(F):
    print('YOK')
    raise SystemExit
t = open(F, encoding='utf-8').read()
if 'Trash.move' in t:
    print('ZATEN UYGULANMIS')
    raise SystemExit
R = [
 ("import 'ui_kit.dart';", "import 'ui_kit.dart';\nimport 'trash_screen.dart';"),
 ("                    } else if (v == 'delfolder') {",
  "                    } else if (v == 'trash') {\n                      Trash.open(context).then((_) => _load());\n                    } else if (v == 'delfolder') {"),
 ("                    const PopupMenuItem(value: 'refresh', child: Text('Yenile')),",
  "                    const PopupMenuItem(value: 'trash', child: Text('\\u00c7\\u00f6p Kutusu')),\n                    const PopupMenuItem(value: 'refresh', child: Text('Yenile')),"),
]
bad = [o[:50] for o, _ in R if t.count(o) != 1]
c1 = t.count('await PdfService.deleteSavedPdf(d.file);')
c2 = t.count('await d.file.delete();')
if bad or c1 != 3 or c2 != 3:
    print('BULUNAMADI', bad, c1, c2)
else:
    for o, n in R:
        t = t.replace(o, n, 1)
    t = t.replace('await PdfService.deleteSavedPdf(d.file);', 'await Trash.move(d.file);')
    t = t.replace('await d.file.delete();', 'await Trash.move(d.file);')
    open(F, 'w', encoding='utf-8').write(t)
    print('cop kutusu baglandi')
PYEOF
