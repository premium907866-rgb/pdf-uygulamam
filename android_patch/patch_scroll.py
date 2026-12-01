# Okuyucu: parmak hizina gore suzulme (hizli = uzun, yavas = kisa). Tolerant.
# Optimize: yeniden cizim en fazla 150 ms'de bir ve sadece kademe degisince; hiz kucuk dalgalanmalarda kademe degismez.
# Buyuk katsayi = daha uzun, ozgur suzulme. Ayarlar'daki carpan (AppSettings.scrollMul) ile olceklenir.
import os
import sys

P = os.path.join(sys.argv[1], 'big_viewer.dart')
s = open(P, encoding='utf-8').read()


def one(t, old, new):
    assert t.count(old) == 1, old[:60]
    return t.replace(old, new)


try:
    s = one(s, "  bool get _drawing => _tool != _Tool.off && !_nav;\n",
            "  VelocityTracker? _vt;\n  int _fb = 1;\n  int _fbAt = 0;\n\n  bool get _drawing => _tool != _Tool.off && !_nav;\n")
    s = one(s, "                onPointerDown: (e) {\n                  _pointers++;\n",
            "                onPointerMove: (e) {\n"
            "                  final vt = _vt;\n"
            "                  if (vt == null || _drawing) return;\n"
            "                  vt.addPosition(e.timeStamp, e.position);\n"
            "                  final now = e.timeStamp.inMilliseconds;\n"
            "                  if (now - _fbAt < 150) return;\n"
            "                  final v = vt.getVelocity().pixelsPerSecond.distance;\n"
            "                  int b = _fb;\n"
            "                  if (v > 2000) {\n"
            "                    b = 2;\n"
            "                  } else if (v < 450) {\n"
            "                    b = 0;\n"
            "                  } else if (_fb == 2 && v < 1600) {\n"
            "                    b = 1;\n"
            "                  } else if (_fb == 0 && v > 700) {\n"
            "                    b = 1;\n"
            "                  }\n"
            "                  if (b != _fb) {\n"
            "                    _fbAt = now;\n"
            "                    setState(() => _fb = b);\n"
            "                  }\n"
            "                },\n"
            "                onPointerDown: (e) {\n"
            "                  _vt = VelocityTracker.withKind(e.kind);\n"
            "                  _vt!.addPosition(e.timeStamp, e.position);\n"
            "                  _pointers++;\n")
    s = one(s, "interactionEndFrictionCoefficient: 0.008,",
            "interactionEndFrictionCoefficient: ((_fb == 2 ? 0.3 : (_fb == 1 ? 0.15 : 0.06)) * AppSettings.scrollMul).clamp(0.01, 0.9).toDouble(),")
    s = "import 'package:flutter/gestures.dart' show VelocityTracker;\nimport 'app_settings.dart';\n" + s
    open(P, 'w', encoding='utf-8').write(s)
    print('dinamik suzulme eklendi (ayarlanabilir)')
except Exception as e:
    print('dinamik suzulme atlandi:', e)
