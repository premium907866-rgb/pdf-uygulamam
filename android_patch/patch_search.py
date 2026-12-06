import os
import sys

P = os.path.join(sys.argv[1], 'big_viewer.dart')
s = open(P, encoding='utf-8').read()
a = "        ('jump', Icons.looks_one_outlined, 'Sayfaya Git', () => _menu('jump')),\n"
if s.count(a) == 1 and s.count('_openSearch') >= 2 and "('search', Icons.search" not in s:
    s = s.replace(a, "        ('search', Icons.search, 'PDF içinde ara', _openSearch),\n" + a, 1)
    open(P, 'w', encoding='utf-8').write(s)
    print('arama: tamam')
else:
    print('arama: isaret yok')
