#!/bin/bash
# Tek seferlik: ozel renk penceresine HEX kodu alani.
python3 - <<'PYEOF'
import os
B = os.environ.get('BV', 'build_proj/lib/big_viewer.dart')
if not os.path.exists(B):
    print('YOK')
    raise SystemExit
t = open(B, encoding='utf-8').read()
A = "              Slider(value: r, min: 0, max: 255, activeColor: Colors.red, onChanged: (v) => set(() => r = v)),\n"
if t.count(A) != 1 or 'HEX kodu' in t:
    print('BULUNAMADI/ATLANDI')
else:
    N = """              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TextFormField(
                  key: ValueKey('${r.round()}-${g.round()}-${b.round()}'),
                  initialValue: '#${r.round().toRadixString(16).padLeft(2, '0')}${g.round().toRadixString(16).padLeft(2, '0')}${b.round().toRadixString(16).padLeft(2, '0')}'.toUpperCase(),
                  decoration: const InputDecoration(labelText: 'HEX kodu', isDense: true, border: OutlineInputBorder()),
                  onFieldSubmitted: (s) {
                    final h = s.replaceAll('#', '').trim();
                    final v = h.length == 6 ? int.tryParse(h, radix: 16) : null;
                    if (v != null) {
                      set(() {
                        r = ((v >> 16) & 255).toDouble();
                        g = ((v >> 8) & 255).toDouble();
                        b = (v & 255).toDouble();
                      });
                    }
                  },
                ),
              ),
"""
    open(B, 'w', encoding='utf-8').write(t.replace(A, N + A, 1))
    print('HEX alani eklendi')
PYEOF
