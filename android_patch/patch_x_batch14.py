# Goruntuleyici: 'Parca Kes' menusu ve 'Sekmeler' dugmesi. Her grup bagimsiz ve tolerant.
import os
import sys

BV = os.path.join(sys.argv[1], 'big_viewer.dart')


def edit(fn, ok, fail):
    try:
        s = open(BV, encoding='utf-8').read()
        s = fn(s)
        open(BV, 'w', encoding='utf-8').write(s)
        print(ok)
    except Exception as e:
        print(fail, e)


def one(s, old, new):
    assert s.count(old) == 1, old[:60]
    return s.replace(old, new)


def g_clip(s):
    assert 'clip_tool.dart' not in s
    s = one(s, "          _mi('jump', Icons.pin_outlined, 'Sayfaya Git'),\n",
           "          _mi('jump', Icons.pin_outlined, 'Sayfaya Git'),\n                  _mi('clip', Icons.content_cut, 'Parça Kes (deftere ekle)'),\n") if False else s
    old = "_mi('jump', Icons.pin_outlined, 'Sayfaya Git'),"
    assert s.count(old) == 1
    s = s.replace(old, old + "\n                  _mi('clip', Icons.content_cut, 'Parça Kes (deftere ekle)'),")
    s = one(s, "    if (v == 'jump') {\n      await _jumpDialog();\n      return;\n    }\n",
            "    if (v == 'jump') {\n      await _jumpDialog();\n      return;\n    }\n"
            "    if (v == 'clip') {\n"
            "      if (_dirty) {\n        _snack('Önce çizimleri kaydedin (✓ Kaydet).');\n        return;\n      }\n"
            "      await ClipTool.run(context, widget.file, _page.value - 1);\n      return;\n    }\n")
    return "import 'clip_tool.dart';\n" + s


edit(g_clip, 'okuyucu: Parca Kes eklendi', 'parca kes atlandi:')


def g_tabs(s):
    assert 'tab_hub.dart' not in s
    s = one(s, "    _view = widget.file;\n    _controller = PdfViewerController();\n",
            "    _view = widget.file;\n    TabHub.register(widget.file, widget.title);\n    _controller = PdfViewerController();\n")
    s = one(s, "    _controller.removeListener(_syncPage);\n    _searcher.removeListener(_onSearch);\n",
            "    TabHub.unregister(widget.file);\n    _controller.removeListener(_syncPage);\n    _searcher.removeListener(_onSearch);\n")
    s = one(s, "              _hb(Icons.search, 'PDF içinde ara', _openSearch),\n",
            "              _hb(Icons.tab, 'Sekmeler', () {\n"
            "                if (_dirty) {\n                  _snack('Önce çizimleri kaydedin (✓ Kaydet).');\n                  return;\n                }\n"
            "                TabHub.show(context, widget.file, widget.title);\n              }),\n"
            "              _hb(Icons.search, 'PDF içinde ara', _openSearch),\n")
    return "import 'tab_hub.dart';\n" + s


edit(g_tabs, 'okuyucu: Sekmeler eklendi', 'sekmeler atlandi:')
