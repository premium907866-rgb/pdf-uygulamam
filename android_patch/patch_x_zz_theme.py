# Tema: + paneli (create_hub) aydinlik/karanlik temaya uyar. Tolerant, her degisiklik bagimsiz.
import os
import sys

P = os.path.join(sys.argv[1], 'create_hub.dart')

pairs = [
    ("backgroundColor: const Color(0xFF16181F),",
     "backgroundColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF16181F) : const Color(0xFFF7F3FF),"),
    ("color: Colors.white.withValues(alpha: it.$1 == 'open' || it.$1 == 'doc' ? 0.03 : 0.07),",
     "color: Theme.of(ctx).colorScheme.onSurface.withValues(alpha: it.$1 == 'open' || it.$1 == 'doc' ? 0.04 : 0.08),"),
    ("border: Border.all(color: Colors.white.withValues(alpha: 0.10)),",
     "border: Border.all(color: Theme.of(ctx).colorScheme.onSurface.withValues(alpha: 0.12)),"),
    ("Icon(it.$3, size: 26, color: const Color(0xFFE5E4E2)),",
     "Icon(it.$3, size: 26, color: Theme.of(ctx).colorScheme.primary),"),
]

try:
    s = open(P, encoding='utf-8').read()
    n = 0
    for old, new in pairs:
        if s.count(old) == 1:
            s = s.replace(old, new)
            n += 1
        else:
            print('tema: bulunamadi', old[:50])
    open(P, 'w', encoding='utf-8').write(s)
    print('tema: + paneli renkleri uyarlandi', n)
except Exception as e:
    print('tema yamasi atlandi:', e)
