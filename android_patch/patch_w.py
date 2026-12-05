import os
import sys

P = os.path.join(sys.argv[1], 'big_viewer.dart')
s = open(P, encoding='utf-8').read()
old = '_wMul = 0.5 + (v - 0.5) / 19.5 * 2.5'
if s.count(old) == 1:
    s = s.replace(old, '_wMul = (v / 3.0).clamp(0.2, 4.0).toDouble()')
    open(P, 'w', encoding='utf-8').write(s)
    print('kalinlik: tamam')
else:
    print('kalinlik: isaret yok')
