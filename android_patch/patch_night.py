# Gece Modu dugmesini goruntuleyiciden kaldirir (yoksa dosyaya dokunmaz).
import re
import sys

PAT = re.compile(
    r"\n[ \t]*IconButton\(\s*tooltip: 'Gece Modu',.*?"
    r"setState\(\(\) => _isDarkPdfMode = !_isDarkPdfMode\),\s*\),",
    re.S,
)
for p in sys.argv[1:]:
    try:
        s = open(p, encoding='utf-8').read()
    except OSError:
        continue
    t, n = PAT.subn("", s, count=1)
    if n:
        open(p, 'w', encoding='utf-8').write(t)
        print('Gece Modu kaldirildi:', p)
