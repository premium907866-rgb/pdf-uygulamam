import os
import sys

L = sys.argv[1]
VP = os.path.join(L, 'big_viewer.dart')
TP = os.path.join(L, 'pdf_pen_toolbar.dart')


def edit(path, pairs, tag):
    s = open(path, encoding='utf-8').read()
    for a, b in pairs:
        if s.count(a) != 1:
            print(tag, ': isaret yok ->', a[:50].replace('\n', ' '))
            return
    for a, b in pairs:
        s = s.replace(a, b, 1)
    open(path, 'w', encoding='utf-8').write(s)
    print(tag, ': tamam')


edit(TP, [
    ('  final ValueChanged<String>? onToolChanged;\n',
     '  final ValueChanged<String>? onToolChanged;\n  final ValueChanged<bool>? onPressureChanged;\n  final ValueChanged<bool>? onSmoothingChanged;\n'),
    ('    this.onToolChanged,\n',
     '    this.onToolChanged,\n    this.onPressureChanged,\n    this.onSmoothingChanged,\n'),
    ('(v) => setState(() => pressure = v)',
     '(v) {\n                setState(() => pressure = v);\n                widget.onPressureChanged?.call(v);\n              }'),
    ('(v) => setState(() => smoothing = v)',
     '(v) {\n                setState(() => smoothing = v);\n                widget.onSmoothingChanged?.call(v);\n              }'),
], 'arac cubugu')

SHAPE = """          if (_shapeFix && !_ruler && s.kind == 0) {
            final fx = ShapeFix.fix(s.pts, _pageSz[pn] ?? const Size(595, 842));
            if (fx != null) fin = _BStroke(fx, s.color, s.widthFrac, 0);
          }
"""
SMOOTH = SHAPE + """          if (identical(fin, s) && fin.kind == 0) {
            var pts = fin.pts;
            var wf = fin.widthFrac;
            if (_smoothOn && pts.length >= 5) {
              for (var k = 0; k < 2; k++) {
                final sp = <Offset>[pts.first];
                for (var i = 1; i < pts.length - 1; i++) {
                  sp.add((pts[i - 1] + pts[i] * 2.0 + pts[i + 1]) / 4.0);
                }
                sp.add(pts.last);
                pts = sp;
              }
            }
            if (_pressOn && _pN > 3) {
              final mean = _pSum / _pN;
              wf = wf * (0.5 + mean).clamp(0.6, 1.5).toDouble();
            }
            fin = _BStroke(pts, fin.color, wf, 0);
          }
"""
FIELDS = """  bool _smoothOn = true;
  bool _pressOn = true;
  double _pSum = 0;
  int _pN = 0;

"""
edit(VP, [
    (SHAPE, SMOOTH),
    ('    _ptr = e.pointer;\n    _livePage = pn;\n    _lastPx = e.localPosition;\n    final n = _normPt(e.localPosition, size);\n    switch (_tool) {',
     '    _ptr = e.pointer;\n    _pSum = 0;\n    _pN = 0;\n    _livePage = pn;\n    _lastPx = e.localPosition;\n    final n = _normPt(e.localPosition, size);\n    switch (_tool) {'),
    ('    final last = _lastPx;\n    // Yakin noktalar',
     '    if (e.kind == PointerDeviceKind.stylus || e.kind == PointerDeviceKind.invertedStylus) {\n      _pSum += e.pressure;\n      _pN++;\n    }\n    final last = _lastPx;\n    // Yakin noktalar'),
    ('  bool _shapeFix = false;\n', FIELDS + '  bool _shapeFix = false;\n'),
    ("      case 'Seçim':\n        _toggleNav();\n        break;\n", "      case 'Seçim':\n        _setAux(1);\n        break;\n"),
    ("    final active = _nav\n        ? 'Seçim'\n", "    final active = _aux == 1\n        ? 'Seçim'\n"),
    ('            onToolChanged: _penEvent,\n',
     '            onToolChanged: _penEvent,\n            onPressureChanged: (v) => _pressOn = v,\n            onSmoothingChanged: (v) => _smoothOn = v,\n'),
], 'goruntuleyici')
