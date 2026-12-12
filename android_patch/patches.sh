#!/bin/bash
# Tek seferlik: cift dokunma yakinlastirmasi dokunulan yere gitsin (ilk sayfaya atlamasin).
python3 - <<'PYEOF'
import os
B = os.environ.get('BV', 'build_proj/lib/big_viewer.dart')
if not os.path.exists(B):
    print('YOK')
    raise SystemExit
t = open(B, encoding='utf-8').read()
A = "      await c.zoomUp(loop: true, zoomCenter: p);\n"
if t.count(A) != 1:
    print('BULUNAMADI')
else:
    N = "      Offset center = p;\n      try {\n        final inv = Matrix4.copy(_controller.value)..invert();\n        center = MatrixUtils.transformPoint(inv, p);\n      } catch (_) {}\n      await c.zoomUp(loop: true, zoomCenter: center);\n"
    open(B, 'w', encoding='utf-8').write(t.replace(A, N, 1))
    print('cift dokunma duzeltildi')
PYEOF
