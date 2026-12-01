# OCR'i Araclar ekranina ve + paneline baglar. Tolerant.
import os
import re
import sys

L = sys.argv[1]

try:
    P = os.path.join(L, 'tools_screen.dart')
    s = open(P, encoding='utf-8').read()
    assert 'ocr_tool.dart' not in s
    a = "import 'tool_registry.dart';\n"
    assert s.count(a) == 1
    s = s.replace(a, a + "import 'ocr_tool.dart';\n")
    b = "    final byKey = <String, RegTool>{};\n"
    assert s.count(b) == 1
    s = s.replace(b, "    ToolRegistry.reg(Icons.manage_search, 'OCR (Metin Tanıma)', Colors.teal, () => OcrTool.pick(context));\n" + b)
    open(P, 'w', encoding='utf-8').write(s)
    print('araclar: OCR eklendi')
except Exception as e:
    print('araclar OCR atlandi:', e)

try:
    P = os.path.join(L, 'create_hub.dart')
    s = open(P, encoding='utf-8').read()
    assert 'ocr_tool.dart' not in s
    a = "      ('doc', 'Belge Aç', Icons.description_outlined),\n"
    assert s.count(a) == 1
    s = s.replace(a, a + "      ('ocr', 'Metin Tara (OCR)', Icons.document_scanner_outlined),\n")
    c = "        case 'doc':\n          await _openDoc(context);\n"
    assert s.count(c) == 1
    s = s.replace(c, c + "        case 'ocr':\n          await OcrTool.pick(context);\n")
    imp = "import 'open_handler.dart';\n"
    assert s.count(imp) == 1
    s = s.replace(imp, imp + "import 'ocr_tool.dart';\n")
    open(P, 'w', encoding='utf-8').write(s)
    print('+ paneli: OCR eklendi')
except Exception as e:
    print('+ paneli OCR atlandi:', e)
