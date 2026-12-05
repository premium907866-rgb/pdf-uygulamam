import os
import sys

P = os.path.join(sys.argv[1], 'pdf_pen_toolbar.dart')
s = open(P, encoding='utf-8').read()
old = 'const Radius.circular(size.width / 2)'
if s.count(old) == 1:
    open(P, 'w', encoding='utf-8').write(s.replace(old, 'Radius.circular(size.width / 2)'))
    print('fix1: tamam')
else:
    print('fix1: isaret yok')
