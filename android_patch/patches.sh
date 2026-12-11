#!/bin/bash
# Tek seferlik: Dosyalar ekranindan defter acilisi.
python3 - <<'PYEOF'
import os

def rep(path, old, new):
    p = 'build_proj/lib/' + path
    if not os.path.exists(p):
        print('YOK', path)
        return
    t = open(p, encoding='utf-8').read()
    if old not in t:
        print('BULUNAMADI', path, old[:50])
        return
    open(p, 'w', encoding='utf-8').write(t.replace(old, new, 1))

rep('files_screen.dart', "import 'main.dart' show PdfService;", "import 'main.dart' show PdfService;\nimport 'big_viewer.dart' show BigPdfViewerScreen;")
rep('files_screen.dart', 'MaterialPageRoute(builder: (_) => ProPdfViewerScreen(title: d.name, sourceFile: d.file, displayFile: d.file)),', 'MaterialPageRoute(builder: (_) => _isNb(d.name) ? BigPdfViewerScreen(file: d.file, title: d.name) : ProPdfViewerScreen(title: d.name, sourceFile: d.file, displayFile: d.file)),')
PYEOF
