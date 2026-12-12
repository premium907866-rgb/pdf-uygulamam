#!/bin/bash
# Tek seferlik: kalem dugmesi/ters uc silgi, 2-3 parmak dokunus geri al/yinele, fosforlu duz cizgi, sayfa temizle.
python3 - <<'PYEOF'
import os
B = os.environ.get('BV', 'build_proj/lib/big_viewer.dart')
if not os.path.exists(B):
    print('YOK')
    raise SystemExit
t = open(B, encoding='utf-8').read()
if '_tmpTool' in t:
    print('ZATEN UYGULANMIS')
    raise SystemExit
R = [
 ("import 'pdf_tabs.dart';",
  "import 'pdf_tabs.dart';\nimport 'package:flutter/gestures.dart' show kSecondaryStylusButton;"),
 ("  int _smoothPasses = 2;\n",
  "  int _smoothPasses = 2;\n  _Tool? _tmpTool;\n  int? _tmpPtr;\n  int _tapStart = 0;\n  int _tapMax = 0;\n  double _tapMove = 0;\n"),
 ("  void _pDown(PointerDownEvent e, int pn, Size size) {\n    _holdP = null;\n",
  "  void _pDown(PointerDownEvent e, int pn, Size size) {\n    _holdP = null;\n    if (_tmpTool == null && _drawing && _ptr == null && _tool != _Tool.eraser && _tool != _Tool.off && (e.kind == PointerDeviceKind.invertedStylus || (e.kind == PointerDeviceKind.stylus && (e.buttons & kSecondaryStylusButton) != 0))) {\n      _tmpTool = _tool;\n      _tmpPtr = e.pointer;\n      _tool = _Tool.eraser;\n    }\n"),
 ("  Future<void> _pUp(PointerUpEvent e) async {",
  "  Future<void> _pUp(PointerUpEvent e) async {\n    await _pUp0(e);\n    final back = _tmpTool;\n    if (back != null && e.pointer == _tmpPtr) {\n      _tmpTool = null;\n      _tmpPtr = null;\n      if (mounted) setState(() => _tool = back);\n    }\n  }\n\n  Future<void> _pUp0(PointerUpEvent e) async {"),
 ("  void _pCancel(PointerCancelEvent e) {\n    _sp.remove(e.pointer);\n",
  "  void _pCancel(PointerCancelEvent e) {\n    _sp.remove(e.pointer);\n    final back = _tmpTool;\n    if (back != null && e.pointer == _tmpPtr) {\n      _tmpTool = null;\n      _tmpPtr = null;\n      _tool = back;\n    }\n"),
 ("          var fin = s;\n",
  "          var fin = s;\n          if (s.kind == 1 && s.pts.length > 2) {\n            var y0 = s.pts.first.dy;\n            var y1 = y0;\n            var sy = 0.0;\n            for (final o in s.pts) {\n              y0 = math.min(y0, o.dy);\n              y1 = math.max(y1, o.dy);\n              sy += o.dy;\n            }\n            if (y1 - y0 < 0.008 && (s.pts.last.dx - s.pts.first.dx).abs() > 0.03) {\n              final ay = sy / s.pts.length;\n              fin = _BStroke([Offset(s.pts.first.dx, ay), Offset(s.pts.last.dx, ay)], s.color, s.widthFrac, 1);\n            }\n          }\n"),
 ("                onPointerMove: (e) {\n                  final vt = _vt;\n",
  "                onPointerMove: (e) {\n                  _tapMove += e.delta.distance;\n                  final vt = _vt;\n"),
 ("                  _pointers++;\n                  _down = _pointers == 1 ? e.position : null;\n",
  "                  _pointers++;\n                  if (_pointers == 1) {\n                    _tapStart = e.timeStamp.inMilliseconds;\n                    _tapMax = 1;\n                    _tapMove = 0;\n                  } else if (_pointers > _tapMax) {\n                    _tapMax = _pointers;\n                  }\n                  _down = _pointers == 1 ? e.position : null;\n"),
 ("                  _pointers = _pointers > 0 ? _pointers - 1 : 0;\n                  final selHit = _selHit;\n",
  "                  _pointers = _pointers > 0 ? _pointers - 1 : 0;\n                  if (_pointers == 0) {\n                    if (_tapMax >= 2 && _tapMax <= 3 && _tool != _Tool.off && e.kind == PointerDeviceKind.touch && e.timeStamp.inMilliseconds - _tapStart < 300 && _tapMove < 16) {\n                      HapticFeedback.selectionClick();\n                      if (_tapMax == 2) {\n                        _undo();\n                      } else {\n                        _redoAct();\n                      }\n                    }\n                    _tapMax = 0;\n                  }\n                  final selHit = _selHit;\n"),
 ("  void _clearPage() {",
  "  Future<void> _confirmClearPage() async {\n    final ok = await showDialog<bool>(\n      context: context,\n      builder: (ctx) => AlertDialog(\n        title: const Text('Bu sayfadaki \\u00e7izimler silinsin mi?'),\n        content: const Text('Hen\\u00fcz kaydedilmemi\\u015f \\u00e7izimler silinir. Geri al ile d\\u00f6nd\\u00fcrebilirsin.'),\n        actions: [\n          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazge\\u00e7')),\n          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sil')),\n        ],\n      ),\n    );\n    if (ok == true) _clearPage();\n  }\n\n  void _clearPage() {"),
 ("        ('pdfinfo', Icons.info_outline_rounded,",
  "        ('clearpage', Icons.layers_clear_outlined, 'Bu sayfadaki \\u00e7izimleri sil', _confirmClearPage),\n        ('pdfinfo', Icons.info_outline_rounded,"),
 ("'addpage', 'studio'", "'addpage', 'clearpage', 'studio'"),
]
bad = [o[:55] for o, _ in R if t.count(o) != 1]
if bad:
    print('BULUNAMADI', bad)
else:
    for o, n in R:
        t = t.replace(o, n, 1)
    open(B, 'w', encoding='utf-8').write(t)
    print('kalem hizlandiricilari baglandi')
PYEOF
