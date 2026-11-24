# Eski (Syncfusion) duzenleme okuyucusunda alt cubuktaki 'Kalem' dugmesini kaldirir.
# Kalem ve diger cizim araclari artik hizli okuyucudaki firca menusunde.
import sys

p = sys.argv[1]
s = open(p, encoding='utf-8').read()
old = (
    "              _ProToolBtn(\n"
    "                icon: Icons.gesture,\n"
    "                label: 'Kalem',\n"
    "                active: false,\n"
    "                onTap: _openPenEditor,\n"
    "              ),\n"
)
if s.count(old) != 1:
    print('kalem dugmesi bulunamadi veya zaten kaldirilmis')
    sys.exit(0)
s = s.replace(old, '')
open(p, 'w', encoding='utf-8').write(s)
print('kalem dugmesi kaldirildi')
