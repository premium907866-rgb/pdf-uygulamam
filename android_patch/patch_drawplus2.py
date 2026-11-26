# Cetvel (duz cizgi) ve lazer isaretci. patch_drawplus uygulanmis olmali. Tolerant, hep ya da hic.
import os
import sys

P = os.path.join(sys.argv[1], 'big_viewer.dart')

try:
    s = open(P, encoding='utf-8').read()
    assert 'ShapeFix' in s and '_ruler' not in s

    def one(old, new):
        global s
        assert s.count(old) == 1, old[:70]
        s = s.replace(old, new)

    one("  _AuxPaint(this.box, this.lasso);\n",
        "  final bool laser;\n  _AuxPaint(this.box, this.lasso, [this.laser = false]);\n")
    one("          ..strokeWidth = 1.6\n          ..color = const Color(0xFF00B0FF),\n",
        "          ..strokeWidth = a.laser ? 5 : 1.6\n          ..strokeCap = StrokeCap.round\n"
        "          ..color = a.laser ? const Color(0xFFFF1744) : const Color(0xFF00B0FF),\n")
    one("      canvas.drawLine(\n        Offset(lp.last.dx",
        "      if (!a.laser) canvas.drawLine(\n        Offset(lp.last.dx")
    one("  bool _shapeFix = false;\n", "  bool _shapeFix = false;\n  bool _ruler = false;\n")
    one("    if (_aux != 1) return null;\n",
        "    if (_aux == 3) {\n"
        "      return (_lassoPath != null && _livePage == pn) ? _AuxPaint(null, _lassoPath, true) : null;\n"
        "    }\n"
        "    if (_aux != 1) return null;\n")
    one("  void _auxUp() {\n    final lp = _lassoPath;\n    _selDrag = null;\n",
        "  void _auxUp() {\n"
        "    if (_aux == 3) {\n"
        "      _selDrag = null;\n"
        "      final mark = _lassoPath;\n"
        "      Future.delayed(const Duration(milliseconds: 900), () {\n"
        "        if (identical(_lassoPath, mark) && _ptr == null) {\n"
        "          _lassoPath = null;\n"
        "          _tick.value++;\n"
        "        }\n"
        "      });\n"
        "      return;\n"
        "    }\n"
        "    final lp = _lassoPath;\n    _selDrag = null;\n")
    one("          if (_shapeFix && s.kind == 0) {\n",
        "          if (_ruler && s.kind == 0 && s.pts.length > 1) {\n"
        "            fin = _BStroke([s.pts.first, s.pts.last], s.color, s.widthFrac, 0);\n"
        "          }\n"
        "          if (_shapeFix && !_ruler && s.kind == 0) {\n")
    one("    } else if (_aux == 1) {\n      if (_sel.isEmpty) {\n",
        "    } else if (_aux == 3) {\n"
        "      children.add(const Padding(\n"
        "        padding: EdgeInsets.only(top: 13),\n"
        "        child: Text('Parmağınla sayfada işaret et; iz kısa sürede kaybolur.', style: TextStyle(fontSize: 12)),\n"
        "      ));\n"
        "    } else if (_aux == 1) {\n      if (_sel.isEmpty) {\n")
    one("                  _toolBtn(Icons.emoji_emotions_outlined, 'Çıkartma', _aux == 2,\n                      () => _setAux(2)),\n",
        "                  _toolBtn(Icons.emoji_emotions_outlined, 'Çıkartma', _aux == 2,\n                      () => _setAux(2)),\n"
        "                  _toolBtn(Icons.straighten, 'Cetvel', _ruler,\n                      () => setState(() => _ruler = !_ruler)),\n"
        "                  _toolBtn(Icons.flare, 'Lazer', _aux == 3, () => _setAux(3)),\n")
    open(P, 'w', encoding='utf-8').write(s)
    print('okuyucu: cetvel ve lazer eklendi')
except Exception as e:
    print('cetvel/lazer yamasi atlandi:', e)
