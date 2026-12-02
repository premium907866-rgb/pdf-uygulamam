# Araclar ekrani: eski numarali gruplar yerine yeni arama + kategori gorunumu. Tolerant.
import os
import sys

P = os.path.join(sys.argv[1], 'tools_screen.dart')

try:
    s = open(P, encoding='utf-8').read()
    old = 'Builder(builder: _hub),'
    assert s.count(old) == 1, 'hub satiri bulunamadi'
    assert 'tools_hub.dart' not in s
    s = s.replace(old, 'const ToolsHubView(),')
    s = "import 'tools_hub.dart';\n" + s
    open(P, 'w', encoding='utf-8').write(s)
    print('araclar: yeni gorunum baglandi')
except Exception as e:
    print('araclar gorunumu atlandi:', e)
