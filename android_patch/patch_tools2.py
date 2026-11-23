# Araclar ekraninda tekrar eden araclari kaldirir (ilk gorunen kalir).
import sys

p = sys.argv[1]
s = open(p, encoding='utf-8').read()
KEYS = ["_pdfToWord),", "_mergePdfs),", "_compressPdf),", "'İmzala'"]
seen = set()
out = []
for line in s.split('\n'):
    t = line.lstrip()
    drop = False
    if t.startswith('_ToolItem('):
        for k in KEYS:
            if k in line:
                if k in seen:
                    drop = True
                seen.add(k)
    if not drop:
        out.append(line)
open(p, 'w', encoding='utf-8').write('\n'.join(out))
print('tekrarlar temizlendi')
