# Araclar ekranina OCR kutusunu (Tarama ve Goruntuleme grubu) ekler. Tolerant.
import os
import sys

P = os.path.join(sys.argv[1], 'tools_screen.dart')
try:
    s = open(P, encoding='utf-8').read()
    assert 'ocr_tool.dart' not in s

    def one(old, new):
        global s
        assert s.count(old) == 1, old[:50]
        s = s.replace(old, new)

    one("import 'tool_registry.dart';\n", "import 'tool_registry.dart';\nimport 'ocr_tool.dart';\n")
    one("    final byKey = <String, RegTool>{};\n",
        "    ToolRegistry.reg(Icons.manage_search, 'OCR Aranabilir PDF', Colors.teal, () => OcrTool.pick(context));\n    final byKey = <String, RegTool>{};\n")
    one("        ('PDFiçindekiResimleriÇıkar', 'PDF İçindeki Resimleri Çıkar', false),\n",
        "        ('PDFiçindekiResimleriÇıkar', 'PDF İçindeki Resimleri Çıkar', false),\n        ('OCRAranabilirPDF', \"PDF'i Aranabilir Yap (OCR)\", false),\n")
    open(P, 'w', encoding='utf-8').write(s)
    print('OCR kutusu eklendi')
except Exception as e:
    print('OCR kutusu atlandi:', e)
