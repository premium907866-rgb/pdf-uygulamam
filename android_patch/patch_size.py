# Ana ekranda dosya boyutunu otomatik KB / MB olarak gosterir (ornek: 251,6 MB).
import sys

p = sys.argv[1]
s = open(p, encoding='utf-8').read()
A = "    final kb = (info.size / 1024).toStringAsFixed(1);\n"
B = "        subtitle: Text('$kb KB'),\n"
assert s.count(A) == 1 and s.count(B) == 1, 'Yama yeri bulunamadi'
s = s.replace(
    A,
    "    final kb = info.size >= 1048576\n"
    "        ? '${(info.size / 1048576).toStringAsFixed(1).replaceAll('.', ',')} MB'\n"
    "        : '${(info.size / 1024).toStringAsFixed(1).replaceAll('.', ',')} KB';\n",
)
s = s.replace(B, "        subtitle: Text(kb),\n")
open(p, 'w', encoding='utf-8').write(s)
print('dosya boyutu MB/KB yapildi')
