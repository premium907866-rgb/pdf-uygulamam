#!/bin/bash
python3 - <<'PYEOF'
import os
p = 'build_proj/lib/big_viewer.dart'
if os.path.exists(p):
    t = open(p, encoding='utf-8').read()
    anchor = "        ('delete', Icons.delete_outline_rounded, "
    if "'addpage', Icons" not in t and anchor in t:
        new = """        ('addpage', Icons.note_add_outlined, 'Sayfa Ekle', () => _menu('addpage')),
        ('stylusonly', Icons.draw_outlined, _stylusOnly ? 'Parmakla da çiz' : 'Sadece kalemle çiz', () {
          setState(() => _stylusOnly = !_stylusOnly);
          _snack(_stylusOnly ? 'Sadece kalem çizer; parmak sayfayı kaydırır.' : 'Parmak da çizer.');
        }),
"""
        t = t.replace(anchor, new + anchor, 1)
        open(p, 'w', encoding='utf-8').write(t)
        print('menu girisleri eklendi')
    else:
        print('ATLANDI')
PYEOF
