# Ana ekrandaki 'Klasorler' filtre sekmesini kaldirir.
import sys

p = sys.argv[1]
s = open(p, encoding='utf-8').read()
old = ", 'Klasörler']"
assert s.count(old) == 1, 'Klasorler sekmesi bulunamadi'
s = s.replace(old, "]")
open(p, 'w', encoding='utf-8').write(s)
print('Klasorler sekmesi kaldirildi')
