# Ana ekrandan "Hizli Araclar" bolumunu kaldirir. Tutmazsa dosya degismez.
import sys

p = sys.argv[1]
s = open(p, encoding='utf-8').read()
A = "                        Row(\n                          children: [\n                            Expanded(\n                              child: Text('Hizli Araclar'"
B = "                        Text('Kutuphanem ("
if A not in s:
    print('Hizli Araclar zaten yok veya bulunamadi')
    sys.exit(0)
i = s.index(A)
j = s.index(B, i)
s = s[:i] + s[j:]
open(p, 'w', encoding='utf-8').write(s)
print('Hizli Araclar kaldirildi')
