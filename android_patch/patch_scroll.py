# Okuyucu: parmak hizina gore suzulme (hizli = uzun, yavas = kisa). Tolerant.
import os
import sys

P = os.path.join(sys.argv[1], 'big_viewer.dart')
s = open(P, encoding='utf-8').read()


def one(t, old, new):
    assert t.count(old) == 1, old[:60]
    return t.replace(old, new)


try:
    s = one(s, "  bool get _drawing => _tool != _Tool.off && !_nav;\n",
            "  VelocityTracker? _vt;\n  int _fb = 1;\n\n  bool get _drawing => _tool != _Tool.off && !_nav;\n")
    s = one(s, "                onPointerDown: (e) {\n                  _pointers++;\n",
            "                onPointerMove: (e) {\n"
            "                  final vt = _vt;\n"
            "                  if (vt == null || _drawing) return;\n"
            "                  vt.addPosition(e.timeStamp, e.position);\n"
            "                  final v = vt.getVelocity().pixelsPerSecond.distance;\n"
            "                  final b = v > 2200 ? 2 : (v < 700 ? 0 : 1);\n"
            "                  if (b != _fb) setState(() => _fb = b);\n"
            "                },\n"
            "                onPointerDown: (e) {\n"
            "                  _vt = VelocityTracker.withKind(e.kind);\n"
            "                  _vt!.addPosition(e.timeStamp, e.position);\n"
            "                  _pointers++;\n")
    s = one(s, "interactionEndFrictionCoefficient: 0.008,",
            "interactionEndFrictionCoefficient: _fb == 2 ? 0.06 : (_fb == 1 ? 0.03 : 0.012),")
    s = "import 'package:flutter/gestures.dart' show VelocityTracker;\n" + s
    open(P, 'w', encoding='utf-8').write(s)
    print('dinamik suzulme eklendi')
except Exception as e:
    print('dinamik suzulme atlandi:', e)
