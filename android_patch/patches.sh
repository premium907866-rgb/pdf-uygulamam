#!/bin/bash
python3 - <<'PYEOF' || true
p='build_proj/lib/files_screen.dart'
s=open(p,encoding='utf-8').read()
A="final fc = _fcol[f] == null ? AppTheme.accent(context) : Color(_fcol[f]!);"
B="Icon(_iconOf(f), color: fc, size: 36)"
if s.count(A)==1 and s.count(B)==1:
    s=s.replace(A,"const pal = [Color(0xFF3B82F6), Color(0xFFA855F7), Color(0xFF10B981), Color(0xFFF97316)];\n                              final fc = _fcol[f] == null ? pal[subFolders.indexOf(f) % 4] : Color(_fcol[f]!);")
    s=s.replace(B,"Icon(_iconOf(f) ?? Icons.folder_rounded, color: fc, size: 38)")
    open(p,'w',encoding='utf-8').write(s)
    print('TAMAM')
else:
    print('BULUNAMADI')
PYEOF
exit 0
