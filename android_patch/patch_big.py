# PDF'leri hizli goruntuleyiciye (big_viewer.dart) yonlendirir; "Duzenle" ile eski editor acilir.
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
rep("  final File? displayFile;\n", "  final File? displayFile;\n  final bool forceEditor;\n")
rep("    this.displayFile,\n  });", "    this.displayFile,\n    this.forceEditor = false,\n  });")
rep("  int _viewerRevision = 0;\n", "  int _viewerRevision = 0;\n  File? _bigFile;\n")
rep("    _activeDisplayFile = widget.sourceFile ?? widget.displayFile;\n",
    "    _activeDisplayFile = widget.sourceFile ?? widget.displayFile;\n"
    "    try {\n"
    "      final bf = _activeDisplayFile;\n"
    "      if (!widget.forceEditor && bf != null && bf.lengthSync() > kBigPdfBytes) {\n"
    "        _bigFile = bf;\n"
    "      }\n"
    "    } catch (_) {}\n")
rep("  Widget build(BuildContext context) {\n    Widget viewer = RepaintBoundary(",
    "  Widget build(BuildContext context) {\n"
    "    final big = _bigFile;\n"
    "    if (big != null) {\n"
    "      var canEdit = false;\n"
    "      try {\n"
    "        canEdit = big.lengthSync() <= kEditMaxBytes;\n"
    "      } catch (_) {}\n"
    "      return BigPdfViewerScreen(\n"
    "        file: big,\n"
    "        title: _fileName,\n"
    "        onEdit: canEdit\n"
    "            ? () => Navigator.pushReplacement(\n"
    "                  context,\n"
    "                  MaterialPageRoute(\n"
    "                    builder: (_) => ProPdfViewerScreen(\n"
    "                      title: _fileName,\n"
    "                      sourceFile: _sourceFile,\n"
    "                      displayFile: big,\n"
    "                      forceEditor: true,\n"
    "                    ),\n"
    "                  ),\n"
    "                )\n"
    "            : null,\n"
    "      );\n"
    "    }\n"
    "    Widget viewer = RepaintBoundary(")
open(p, 'w', encoding='utf-8').write(s)
print('buyuk dosya yamasi uygulandi')
