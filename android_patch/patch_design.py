import os
import re
import sys

L = sys.argv[1]

MAP = {
    '1558E8': '0B0C10', 'E4ECFF': 'E7E9ED', 'ECEEFA': 'E9EBEF', 'F0F1FA': 'FFFFFF',
    'F4F5FC': 'F1F2F4', '101D43': '0B0C10', '2B3557': '3A3D46', '78839F': '7C818C',
    'E9EAF3': 'E3E5E9', 'ECE9FF': 'E7E9ED', '8064E9': '2A2D36', 'E3F1EF': 'E7E9ED',
    '168A7C': '2A2D36', 'FFEEE3': 'E7E9ED', 'F18428': '2A2D36', '7B6CF0': '16181F',
    'DCD6FF': 'E2E4E9', 'F7F6FB': 'F6F7F9', 'EDEBF7': 'EBEDF1', 'F9F8FD': 'F9FAFB',
    'EDEBF4': 'EBEDF1', '5B4FD6': '16181F', 'F5F3FF': 'F1F2F4',
}
RX = re.compile(r'0x[Ff][Ff]([0-9A-Fa-f]{6})')


def sub(m):
    k = m.group(1).upper()
    return '0xFF' + MAP[k] if k in MAP else m.group(0)


n = 0
for fn in sorted(os.listdir(L)):
    if not fn.endswith('.dart'):
        continue
    p = os.path.join(L, fn)
    try:
        s = open(p, encoding='utf-8').read()
    except Exception:
        continue
    t = RX.sub(sub, s)
    if t != s:
        open(p, 'w', encoding='utf-8').write(t)
        n += 1
print('renkler: dosya sayisi', n)


def edit(name, pairs, tag):
    p = os.path.join(L, name)
    try:
        s = open(p, encoding='utf-8').read()
    except Exception as e:
        print(tag, ': dosya yok', e)
        return
    for a, b, c in pairs:
        if s.count(a) != c:
            print(tag, ': isaret yok ->', a[:70].replace('\n', ' '), s.count(a))
            return
    for a, b, c in pairs:
        s = s.replace(a, b)
    open(p, 'w', encoding='utf-8').write(s)
    print(tag, ': tamam')


ROWOLD = ("        padding: const EdgeInsets.symmetric(vertical: 12),\n"
          "        decoration: BoxDecoration(\n"
          "          border: Border(bottom: BorderSide(color: AppTheme.line(context), width: 0.8)),\n"
          "        ),\n")
ROWNEW = ("        padding: const EdgeInsets.all(12),\n"
          "        margin: const EdgeInsets.only(bottom: 10),\n"
          "        decoration: BoxDecoration(\n"
          "          color: Colors.white,\n"
          "          borderRadius: BorderRadius.circular(18),\n"
          "          boxShadow: const [AppTheme.shadow],\n"
          "        ),\n")
edit('files_screen.dart', [
    (ROWOLD, ROWNEW, 2),
    ("style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold, color: txt),",
     "style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -0.8, color: txt),", 1),
], 'dosya kartlari')

edit('home_hero.dart', [
    ("Text(t, style: TextStyle(color: AppTheme.text(context), fontSize: 21, fontWeight: FontWeight.bold)),",
     "Text(t, style: TextStyle(color: AppTheme.text(context), fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.5)),", 1),
], 'ana sayfa baslik')
