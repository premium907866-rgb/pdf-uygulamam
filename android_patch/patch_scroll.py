# Okuyucu: parmak hizina gore suzulme (hizli = uzun, yavas = kisa) + PDF acilirken donen gosterge. Tolerant.
import os
import sys

P = os.path.join(sys.argv[1], 'big_viewer.dart')
s = open(P, encoding='utf-8').read()


def step(name, fn):
    global s
    try:
        s = fn(s)
        print('ok:', name)
    except Exception as e:
        print('atlandi:', name, e)


def one(t, old, new):
    assert t.count(old) == 1, old[:60]
    return t.replace(old, new)


def speed(t):
    t = one(t, "  bool get _drawing => _tool != _Tool.off && !_nav;\n",
            "  VelocityTracker? _vt;\n  int _fb = 1;\n\n  bool get _drawing => _tool != _Tool.off && !_nav;\n")
    t = one(t, "                onPointerDown: (e) {\n                  _pointers++;\n",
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
    t = one(t, "interactionEndFrictionCoefficient: 0.008,",
            "interactionEndFrictionCoefficient: _fb == 2 ? 0.08 : (_fb == 1 ? 0.02 : 0.003),")
    return "import 'package:flutter/gestures.dart' show VelocityTracker;\n" + t


step('dinamik suzulme', speed)

step('acilis gostergesi', lambda t: one(
    t,
    "            Positioned(\n              top: 0,\n              left: 0,\n              right: 0,\n",
    "            ValueListenableBuilder<int>(\n"
    "              valueListenable: _total,\n"
    "              builder: (c, t, _) => t > 0\n"
    "                  ? const SizedBox.shrink()\n"
    "                  : const IgnorePointer(\n"
    "                      child: Center(child: CircularProgressIndicator()),\n"
    "                    ),\n"
    "            ),\n"
    "            Positioned(\n              top: 0,\n              left: 0,\n              right: 0,\n"))

open(P, 'w', encoding='utf-8').write(s)
