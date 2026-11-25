# Vurgu ve Notlar listesi: Araclar'a kutu + okuyucu menusune satir. Tolerant.
import os
import sys

L = sys.argv[1]

try:
    P = os.path.join(L, 'tools_screen.dart')
    s = open(P, encoding='utf-8').read()
    assert 'notes_list.dart' not in s

    def one(old, new):
        global s
        assert s.count(old) == 1, old[:60]
        s = s.replace(old, new)

    one("import 'tool_registry.dart';\n", "import 'tool_registry.dart';\nimport 'notes_list.dart';\n")
    one("    final byKey = <String, RegTool>{};\n",
        "    ToolRegistry.reg(Icons.sticky_note_2_outlined, 'Vurgu ve Notlar', Colors.amber.shade800, () => NotesList.pick(context));\n"
        "    final byKey = <String, RegTool>{};\n")
    one("        ('FormDoldur', 'Form Doldur', false),\n",
        "        ('FormDoldur', 'Form Doldur', false),\n        ('VurguveNotlar', 'Vurgu ve Notlar', false),\n")
    open(P, 'w', encoding='utf-8').write(s)
    print('araclar: Vurgu ve Notlar eklendi')
except Exception as e:
    print('araclar vurgu atlandi:', e)

try:
    P = os.path.join(L, 'big_viewer.dart')
    s = open(P, encoding='utf-8').read()
    assert 'notes_list.dart' not in s

    def one2(old, new):
        global s
        assert s.count(old) == 1, old[:60]
        s = s.replace(old, new)

    one2("_mi('form', Icons.edit_document, 'Formu Doldur'),\n",
         "_mi('form', Icons.edit_document, 'Formu Doldur'),\n"
         "                  _mi('notes', Icons.sticky_note_2_outlined, 'Vurgu ve Notlar'),\n")
    one2("    if (v == 'form') {\n",
         "    if (v == 'notes') {\n"
         "      await NotesList.showFile(context, widget.file, widget.title);\n"
         "      return;\n"
         "    }\n"
         "    if (v == 'form') {\n")
    s = "import 'notes_list.dart';\n" + s
    open(P, 'w', encoding='utf-8').write(s)
    print('okuyucu: Vurgu ve Notlar menusu eklendi')
except Exception as e:
    print('okuyucu vurgu atlandi:', e)
