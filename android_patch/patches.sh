#!/bin/bash
python3 - <<'PYEOF' || true
p='build_proj/lib/app_theme.dart'
s=open(p,encoding='utf-8').read()
A='accent: Color(0xFF90AFFF),'
B='onAccent: Color(0xFF071A3C),'
if s.count(A)==1 and s.count(B)==1:
    s=s.replace(A,'accent: Color(0xFF2F6BFF),').replace(B,'onAccent: Colors.white,')
    open(p,'w',encoding='utf-8').write(s)
    print('TAMAM')
else:
    print('BULUNAMADI')
PYEOF
exit 0
