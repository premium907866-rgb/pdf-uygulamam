#!/bin/bash
# Tek seferlik: kalem cubugu yeni olaylari + parametreleri goruntuleyiciye baglanir.
python3 - <<'PYEOF'
import os
p = 'build_proj/lib/big_viewer.dart'
if not os.path.exists(p):
    print('YOK')
else:
    t = open(p, encoding='utf-8').read()
    F = '  bool _stylusOnly = false;\n'
    S = 'for (var k = 0; k < 2; k++) {'
    D = "      default:\n        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$n yakında.')));"
    P = '            onSmoothingChanged: (v) => _smoothOn = v,\n'
    miss = [x[:40] for x in (F, S, D, P) if x not in t]
    if '_smoothPasses' in t or miss:
        print('ATLANDI/BULUNAMADI', miss)
    else:
        newD = """      default:
        if (n.startsWith('SilgiBoyut:')) {
          setState(() => _eraseMul = double.tryParse(n.substring(11)) ?? 1.0);
        } else if (n.startsWith('SilgiMod:')) {
          setState(() => _eraseMode = n.endsWith('1') ? 1 : 0);
        } else if (n.startsWith('SadeceKalem:')) {
          setState(() => _stylusOnly = n.endsWith('1'));
        } else if (n.startsWith('Yumusatma:')) {
          setState(() => _smoothPasses = int.tryParse(n.substring(10)) ?? 2);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$n yakında.')));
        }"""
        t = t.replace(F, F + '  int _smoothPasses = 2;\n', 1)
        t = t.replace(S, 'for (var k = 0; k < _smoothPasses; k++) {', 1)
        t = t.replace(D, newD, 1)
        t = t.replace(P, P + '            stylusOnly: _stylusOnly,\n            eraseMode: _eraseMode,\n', 1)
        open(p, 'w', encoding='utf-8').write(t)
        print('kalem cubugu baglandi')
PYEOF
