# big_viewer.dart: sade arac cubugu + acilan PDF'i Son Kullanilanlar'a yaz. Her adim tolerant.
import os
import sys

P = os.path.join(sys.argv[1], 'big_viewer.dart')
s = open(P, encoding='utf-8').read()


def step(name, fn):
    global s
    try:
        t = fn(s)
        s = t
        print('ok:', name)
    except Exception as e:
        print('atlandi:', name, e)


def one(t, old, new):
    assert t.count(old) == 1, old[:50]
    return t.replace(old, new)


# 1) Son kullanilanlar kaydi
if 'recent_store.dart' not in s:
    step('import', lambda t: one(t, "import 'main.dart' show PdfService;\n",
                                 "import 'main.dart' show PdfService;\nimport 'recent_store.dart' show RecentStore;\n"))
    step('hook', lambda t: one(t, "    _view = widget.file;\n    _controller = PdfViewerController();\n",
                               "    _view = widget.file;\n    RecentStore.add(widget.file.path, widget.title);\n    _controller = PdfViewerController();\n"))

# 2) Ust cubuk: cizerken kompakt islem cubugu
DRAWTOP = '''  Widget _drawTop(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainer.withValues(alpha: 0.96),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 52,
          child: Row(
            children: [
              IconButton(
                tooltip: 'Kapat',
                icon: const Icon(Icons.close),
                onPressed: () => _setTool(_Tool.off),
              ),
              IconButton(
                tooltip: 'Geri al',
                icon: const Icon(Icons.undo),
                onPressed: _hist.isEmpty ? null : _undo,
              ),
              IconButton(
                tooltip: 'Yinele',
                icon: const Icon(Icons.redo),
                onPressed: _redo.isEmpty ? null : _redoAct,
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: _toggleNav,
                icon: Icon(
                  _nav ? Icons.edit_outlined : Icons.pan_tool_alt_outlined,
                  size: 18,
                ),
                label: Text(_nav ? 'Çiz' : 'Kaydır'),
              ),
              const SizedBox(width: 4),
              FilledButton.icon(
                onPressed: _saveInk,
                icon: Badge(
                  smallSize: 8,
                  isLabelVisible: _dirty,
                  child: const Icon(Icons.check, size: 18),
                ),
                label: const Text('Kaydet'),
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    );
  }

'''
if '_drawTop' not in s:
    step('drawTop', lambda t: one(t, "  Widget _drawBar(BuildContext context) {\n", DRAWTOP + "  Widget _drawBar(BuildContext context) {\n"))
    step('topswitch', lambda t: one(
        t,
        "child: _searchOpen ? _searchBar(context) : _header(context),",
        "child: _searchOpen\n                        ? _searchBar(context)\n                        : (_tool != _Tool.off\n                            ? _drawTop(context)\n                            : _header(context)),"))

# 3) Alt cubuk: Kaydir/Geri/Yinele/Kaydet/Kapat dugmelerini cikar


def cut(t):
    a = t.index("                  const SizedBox(width: 6),\n                  _toolBtn(\n                    _nav ?")
    endm = "() => _setTool(_Tool.off)),\n"
    b = t.index(endm, a) + len(endm)
    assert b - a < 2500
    return t[:a] + t[b:]


step('altbar', cut)

# 4) Secenek satiri: yazi duzelt / karart icin gizle; ipucu sadece gerektiginde
step('opts', lambda t: one(
    t,
    "            SizedBox(\n              height: 44,\n              child: ListView(",
    "            if (_tool != _Tool.fix && !isRedact)\n              SizedBox(\n              height: 44,\n              child: ListView("))
step('hint', lambda t: one(
    t,
    "            Padding(\n              padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),",
    "            if (big || isRedact || _tool == _Tool.fix)\n            Padding(\n              padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),"))

open(P, 'w', encoding='utf-8').write(s)
