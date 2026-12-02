# Araclar ekrani: yeni Arac Merkezi gorunumu; eski ust cubuk ve numarali gruplar kalkar. Tolerant.
import os
import sys

P = os.path.join(sys.argv[1], 'tools_screen.dart')

try:
    s = open(P, encoding='utf-8').read()
    assert 'tools_hub.dart' not in s
    old = 'Builder(builder: _hub),'
    assert s.count(old) == 1, 'hub satiri bulunamadi'
    s = s.replace(old, 'const ToolsHubView(),')
    bar = "      appBar: AppBar(title: const Text('Araçlar')),\n"
    if s.count(bar) == 1:
        s = s.replace(bar, '')
    s = "import 'tools_hub.dart';\n" + s
    open(P, 'w', encoding='utf-8').write(s)
    print('araclar: yeni Arac Merkezi baglandi')
except Exception as e:
    print('araclar gorunumu atlandi:', e)
