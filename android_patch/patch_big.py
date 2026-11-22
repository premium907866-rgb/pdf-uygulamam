# Buyuk PDF'leri hizli goruntuleyiciye (big_viewer.dart) yonlendirir.
import sys

p = sys.argv[1]
s = open(p, encoding='utf-8').read()
if 'BigPdfViewerScreen' in s:
    print('buyuk dosya yamasi zaten var')
    sys.exit(0)


def rep(old, new):
    global s
    assert s.count(old) == 1, 'Yama yeri bulunamadi: ' + old[:50]
    s = s.replace(old, new)


rep("import 'main.dart' show PdfService;\n",
    "import 'big_viewer.dart';\nimport 'main.dart' show PdfService;\n")
rep("  int _viewerRevision = 0;\n",
    "  int _viewerRevision = 0;\n  File? _bigFile;\n")
rep("    _activeDisplayFile = widget.sourceFile ?? widget.displayFile;\n",
    "    _activeDisplayFile = widget.sourceFile ?? widget.displayFile;\n"
    "    try {\n"
    "      final bf = _activeDisplayFile;\n"
    "      if (bf != null && bf.lengthSync() > kBigPdfBytes) _bigFile = bf;\n"
    "    } catch (_) {}\n")
rep("  Widget build(BuildContext context) {\n    Widget viewer = RepaintBoundary(",
    "  Widget build(BuildContext context) {\n"
    "    final big = _bigFile;\n"
    "    if (big != null) {\n"
    "      return BigPdfViewerScreen(file: big, title: _fileName);\n"
    "    }\n"
    "    Widget viewer = RepaintBoundary(")
open(p, 'w', encoding='utf-8').write(s)
print('buyuk dosya yamasi uygulandi')
