# Araclar ekranina 'Bos Defter' ekler. Tolerant.
import os
import sys

try:
    P = os.path.join(sys.argv[1], 'tools_screen.dart')
    s = open(P, encoding='utf-8').read()
    assert 'paper_tool.dart' not in s

    def one(old, new):
        global s
        assert s.count(old) == 1, old[:60]
        s = s.replace(old, new)

    one("import 'tool_registry.dart';\n",
        "import 'tool_registry.dart';\nimport 'paper_tool.dart';\n")
    one("    final byKey = <String, RegTool>{};\n",
        "    ToolRegistry.reg(Icons.note_add_outlined, 'Boş Defter', Colors.indigo, () => PaperTool.run(context));\n"
        "    final byKey = <String, RegTool>{};\n")
    one("        ('FormDoldur', 'Form Doldur', false),\n",
        "        ('FormDoldur', 'Form Doldur', false),\n        ('BoşDefter', 'Boş Defter', false),\n")
    open(P, 'w', encoding='utf-8').write(s)
    print('araclar: bos defter eklendi')
except Exception as e:
    print('bos defter yamasi atlandi:', e)
