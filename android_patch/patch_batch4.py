# Okuyucu menusune 'Yapiskan Not Ekle'. Tolerant.
import os
import sys

L = sys.argv[1]

try:
    P = os.path.join(L, 'big_viewer.dart')
    s = open(P, encoding='utf-8').read()
    assert 'sticky_note.dart' not in s

    def one(old, new):
        global s
        assert s.count(old) == 1, old[:60]
        s = s.replace(old, new)

    one("_mi('form', Icons.edit_document, 'Formu Doldur'),\n",
        "_mi('form', Icons.edit_document, 'Formu Doldur'),\n"
        "                  _mi('sticky', Icons.sticky_note_2, 'Yapışkan Not Ekle'),\n")
    one("    if (v == 'form') {\n",
        "    if (v == 'sticky') {\n"
        "      if (_dirty) {\n        _snack('Önce çizimleri kaydedin (✓ Kaydet).');\n        return;\n      }\n"
        "      final noteOut = await StickyNote.make(context, widget.file, _page.value);\n"
        "      if (noteOut != null) await _applyBytes(noteOut, 'Not eklendi.');\n"
        "      return;\n"
        "    }\n"
        "    if (v == 'form') {\n")
    s = "import 'sticky_note.dart';\n" + s
    open(P, 'w', encoding='utf-8').write(s)
    print('okuyucu: Yapiskan Not eklendi')
except Exception as e:
    print('yapiskan not atlandi:', e)
