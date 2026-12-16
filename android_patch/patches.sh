#!/bin/bash
# Belge menusu: tekrar eden "Resim Ekle / Degistir" satiri kaldirildi (Daha fazla > Gorsel ayni islevi yapiyor).
python3 - <<'PYEOF'
g='build_proj/lib/big_viewer.dart'
try:
    t=open(g,encoding='utf-8').read()
except Exception:
    print('BULUNAMADI big_viewer yok'); raise SystemExit
a="['form', 'imgplace', 'fixtext', 'redact',"
b="['form', 'fixtext', 'redact',"
if t.count(a)==1:
    open(g,'w',encoding='utf-8').write(t.replace(a,b)); print('big_viewer OK')
else:
    print('BULUNAMADI belge menusu grubu')
PYEOF
