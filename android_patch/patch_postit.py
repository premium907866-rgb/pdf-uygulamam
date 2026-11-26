# Gercek post-it: sayfa uzerinde canli katman, ayni pencerede duzenleme paneli. Hepsi birlikte uygulanir ya da hic. Tolerant.
import os
import re
import sys

L = sys.argv[1]
P = os.path.join(L, 'big_viewer.dart')

try:
    s = open(P, encoding='utf-8').read()
    assert "postit.dart" not in s

    def one(old, new):
        global s
        assert s.count(old) == 1, old[:70]
        s = s.replace(old, new)

    # alan + dispose
    one("  final ValueNotifier<int> _tick = ValueNotifier<int>(0);\n",
        "  final ValueNotifier<int> _tick = ValueNotifier<int>(0);\n"
        "  late final PostItController _postits = PostItController(widget.file.path)..load();\n")
    one("    _tick.dispose();\n", "    _postits.dispose();\n    _tick.dispose();\n")

    # sayfa katmani
    one("      ),\n    ];\n  }\n\n  // ---- Kaydetme ve dosya degisimi ----",
        "      ),\n"
        "      Positioned.fill(\n"
        "        child: PostItLayer(\n"
        "          controller: _postits,\n"
        "          page: pn,\n"
        "          pageSize: pageRect.size,\n"
        "          zoom: () => _controller.value.getMaxScaleOnAxis(),\n"
        "          onEdit: (n) => PostItUi.edit(context, _postits, n),\n"
        "          onMenu: (n) => PostItUi.menu(context, _postits, n),\n"
        "        ),\n"
        "      ),\n"
        "    ];\n  }\n\n  // ---- Kaydetme ve dosya degisimi ----")

    # post-it'e dokununca tam ekran gecisi olmasin
    one("                  if (!_drawing &&\n                      d != null &&\n",
        "                  if (!_drawing &&\n                      !PostItHub.busy &&\n                      d != null &&\n")

    # menu satirlari
    one("_mi('sticky', Icons.sticky_note_2, 'Yapışkan Not Ekle'),\n",
        "_mi('sticky', Icons.sticky_note_2, 'Post-it Ekle'),\n"
        "                  _mi('stickyburn', Icons.layers_outlined, 'Post-itleri sayfaya işle'),\n")

    # islevler
    new_handler = (
        "    if (v == 'sticky') {\n"
        "      await PostItUi.addNew(context, _postits, _page.value);\n"
        "      return;\n"
        "    }\n"
        "    if (v == 'stickyburn') {\n"
        "      if (_dirty) {\n        _snack('Önce çizimleri kaydedin (✓ Kaydet).');\n        return;\n      }\n"
        "      if (_postits.notes.isEmpty) {\n        _snack('Henüz post-it yok.');\n        return;\n      }\n"
        "      final burnOut = await PostItUi.burn(widget.file, _postits);\n"
        "      if (burnOut != null) {\n"
        "        await _applyBytes(burnOut, 'Post-it’ler sayfaya işlendi.');\n"
        "        _postits.clearAll();\n"
        "      }\n"
        "      return;\n"
        "    }\n"
    )
    s, cnt = re.subn(r"    if \(v == 'sticky'\) \{\n.*?\n    \}\n", lambda m: new_handler, s, count=1, flags=re.S)
    assert cnt == 1, 'sticky isleyicisi bulunamadi'

    s = "import 'postit.dart';\n" + s
    open(P, 'w', encoding='utf-8').write(s)
    print('okuyucu: gercek post-it eklendi')
except Exception as e:
    print('post-it yamasi atlandi:', e)
