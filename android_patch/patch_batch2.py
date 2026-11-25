# Gelismis sayfa numarasi, PDF karsilastir araclari + aramada bulunan kelimeye turuncu cerceve. Tolerant.
import os
import sys

L = sys.argv[1]

# ---------- tools_screen.dart ----------
try:
    P = os.path.join(L, 'tools_screen.dart')
    s = open(P, encoding='utf-8').read()
    assert 'page_numbers.dart' not in s

    def one(old, new):
        global s
        assert s.count(old) == 1, old[:60]
        s = s.replace(old, new)

    one("import 'tool_registry.dart';\n",
        "import 'tool_registry.dart';\nimport 'page_numbers.dart';\nimport 'compare_tool.dart';\n")
    one("    final byKey = <String, RegTool>{};\n",
        "    ToolRegistry.reg(Icons.format_list_numbered, 'Gelişmiş Sayfa Numarası', Colors.deepPurple, () => PageNumberTool.run(context));\n"
        "    ToolRegistry.reg(Icons.compare, 'PDF Karşılaştır', Colors.teal, () => CompareTool.run(context));\n"
        "    final byKey = <String, RegTool>{};\n")
    one("        ('FormDoldur', 'Form Doldur', false),\n",
        "        ('FormDoldur', 'Form Doldur', false),\n        ('GelişmişSayfaNumarası', 'Gelişmiş Sayfa Numarası', false),\n")
    one("        ('ProSayfaStüdyosu', 'Pro Sayfa Stüdyosu', true),\n",
        "        ('ProSayfaStüdyosu', 'Pro Sayfa Stüdyosu', true),\n        ('PDFKarşılaştır', 'PDF Karşılaştır', false),\n")
    open(P, 'w', encoding='utf-8').write(s)
    print('araclar: sayfa numarasi + karsilastir eklendi')
except Exception as e:
    print('araclar yamasi atlandi:', e)

# ---------- big_viewer.dart: bulunan kelimeye cerceve ----------
try:
    P = os.path.join(L, 'big_viewer.dart')
    s = open(P, encoding='utf-8').read()
    assert '_currentMatchOutline' not in s

    def one2(old, new):
        global s
        assert s.count(old) == 1, old[:60]
        s = s.replace(old, new)

    one2("  void _onSearch() {\n",
         "  void _currentMatchOutline(Canvas canvas, Rect pageRect, PdfPage page) {\n"
         "    try {\n"
         "      final i = _searcher.currentIndex;\n"
         "      if (i == null || i < 0 || i >= _searcher.matches.length) return;\n"
         "      final dynamic m = _searcher.matches[i];\n"
         "      if (m.pageNumber != page.pageNumber) return;\n"
         "      final dynamic r = m.bounds.toRectInPageRect(page: page, pageRect: pageRect);\n"
         "      final Rect rr = (r as Rect).inflate(2);\n"
         "      canvas.drawRRect(\n"
         "        RRect.fromRectAndRadius(rr, const Radius.circular(3)),\n"
         "        Paint()\n"
         "          ..style = PaintingStyle.stroke\n"
         "          ..strokeWidth = 2.5\n"
         "          ..color = const Color(0xFFFF6D00),\n"
         "      );\n"
         "    } catch (_) {}\n"
         "  }\n\n"
         "  void _onSearch() {\n")
    one2("                    pagePaintCallbacks: [\n",
         "                    pagePaintCallbacks: [\n                      _currentMatchOutline,\n")
    open(P, 'w', encoding='utf-8').write(s)
    print('okuyucu: bulunan kelimeye cerceve eklendi')
except Exception as e:
    print('okuyucu cerceve atlandi:', e)
