# Maskeleme bandi: yari opak, genis, duz uclu serit (kind 3). Cizim cubugunda 'Bant'. Cetvel acikken duz seritler cizilir. Tolerant.
import os
import sys

BV = os.path.join(sys.argv[1], 'big_viewer.dart')


def one(s, old, new):
    assert s.count(old) == 1, old[:70]
    return s.replace(old, new)


try:
    s = open(BV, encoding='utf-8').read()
    assert '_tape' not in s
    s = one(s, "  final color = s.kind == 1 ? s.color.withValues(alpha: 0.35) : s.color;\n",
            "  final color = s.kind == 1\n      ? s.color.withValues(alpha: 0.35)\n      : (s.kind == 3 ? s.color.withValues(alpha: 0.88) : s.color);\n")
    s = one(s, "    ..strokeCap = s.kind == 1 ? StrokeCap.butt : StrokeCap.round\n",
            "    ..strokeCap = (s.kind == 1 || s.kind == 3) ? StrokeCap.butt : StrokeCap.round\n")
    s = one(s, "          pen.lineCap = kind == 1 ? sf.PdfLineCap.flat : sf.PdfLineCap.round;\n",
            "          pen.lineCap = (kind == 1 || kind == 3) ? sf.PdfLineCap.flat : sf.PdfLineCap.round;\n")
    s = one(s, "          if (kind == 1) g.setTransparency(0.35);\n",
            "          if (kind == 1) g.setTransparency(0.35);\n          if (kind == 3) g.setTransparency(0.88);\n")
    s = one(s, "  bool get _drawing => _tool != _Tool.off && !_nav;\n",
            "  bool _tape = false;\n\n  bool get _drawing => _tool != _Tool.off && !_nav;\n")
    s = one(s, "  void _setTool(_Tool t) {\n", "  void _setTool(_Tool t) {\n    _tape = false;\n")
    s = one(s,
            "        final kind = _tool == _Tool.hl ? 1 : (_tool == _Tool.line ? 2 : 0);\n"
            "        _live = _BStroke([n], _toolColor[_tool]!, _widthFor(_tool), kind);\n",
            "        final kind = _tool == _Tool.hl ? (_tape ? 3 : 1) : (_tool == _Tool.line ? 2 : 0);\n"
            "        _live = _BStroke([n], _toolColor[_tool]!, _widthFor(_tool) * (kind == 3 ? 1.5 : 1.0), kind);\n")
    s = one(s,
            "                  _toolBtn(Icons.highlight, 'Vurgu', _tool == _Tool.hl,\n"
            "                      () => _setTool(_Tool.hl)),\n",
            "                  _toolBtn(Icons.highlight, 'Vurgu', _tool == _Tool.hl && !_tape,\n"
            "                      () => _setTool(_Tool.hl)),\n"
            "                  _toolBtn(Icons.horizontal_rule, 'Bant', _tool == _Tool.hl && _tape, () {\n"
            "                    _setTool(_Tool.hl);\n"
            "                    setState(() => _tape = true);\n"
            "                  }),\n")
    open(BV, 'w', encoding='utf-8').write(s)
    print('okuyucu: maskeleme bandi eklendi')
except Exception as e:
    print('maskeleme bandi atlandi:', e)
