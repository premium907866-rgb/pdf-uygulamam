#!/bin/bash
# Tek seferlik: Damga kategorisi cikartma panelinden kaldirilir.
python3 - <<'PYEOF'
import os
p = 'build_proj/lib/big_viewer.dart'
if not os.path.exists(p):
    print('YOK')
else:
    t = open(p, encoding='utf-8').read()
    a = "'Nesne', 'Damga']"
    if t.count(a) != 1:
        print('BULUNAMADI')
    else:
        open(p, 'w', encoding='utf-8').write(t.replace(a, "'Nesne']", 1))
        print('damga kategorisi kaldirildi')
PYEOF
