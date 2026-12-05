# TEMIZLIK: kalem/cizim cubugu arayuzu ve uc nokta (⋯) menusu kaldirilir. Arac fonksiyonlari (_menu, _setTool, kaydetme...) durur. Tolerant.
import os
import re
import sys

L = sys.argv[1]
P = os.path.join(L, 'big_viewer.dart')


def scan_str(s, i):
    """s[i] bir tirnak ise metnin bitisinden sonraki konumu dondur."""
    q = s[i]
    if s.startswith(q * 3, i):
        e = s.find(q * 3, i + 3)
        return e + 3 if e >= 0 else len(s)
    raw = i > 0 and s[i - 1] == 'r'
    k = i + 1
    n = len(s)
    while k < n:
        c = s[k]
        if c == '\\' and not raw:
            k += 2
            continue
        if c == q:
            return k + 1
        if c == '\n':
            return k
        k += 1
    return n


def match(s, i, o, c):
    """s[i] == o ise eslesen kapanisin konumu."""
    d = 0
    n = len(s)
    k = i
    while k < n:
        ch = s[k]
        if ch in '\'"':
            k = scan_str(s, k)
            continue
        if ch == '/' and s.startswith('//', k):
            k = s.find('\n', k)
            if k < 0:
                return -1
            continue
        if ch == o:
            d += 1
        elif ch == c:
            d -= 1
            if d == 0:
                return k
        k += 1
    return -1


def remove_member(s, name):
    m = re.search(r'^  (?:static )?[A-Za-z_<>?,\[\] ]+? ' + re.escape(name) + r'\(', s, re.M)
    if not m:
        return s, False
    start = m.start()
    p = s.find('(', m.end() - 1)
    pe = match(s, p, '(', ')')
    if pe < 0:
        return s, False
    k = pe + 1
    while k < len(s) and s[k] in ' \n':
        k += 1
    if s.startswith('{', k):
        end = match(s, k, '{', '}')
        if end < 0:
            return s, False
        end += 1
    elif s.startswith('=>', k):
        k2 = k
        d = 0
        while k2 < len(s):
            ch = s[k2]
            if ch in '\'"':
                k2 = scan_str(s, k2)
                continue
            if ch in '([{':
                d += 1
            elif ch in ')]}':
                d -= 1
            elif ch == ';' and d == 0:
                break
            k2 += 1
        end = k2 + 1
    else:
        return s, False
    rest = s[end:]
    if not rest.startswith('\n'):
        return s, False
    nxt = re.match(r'\n+(?=(  [A-Za-z@/_]|\}|class |\Z))', rest)
    if not nxt:
        return s, False
    return s[:start] + s[end:].lstrip('\n'), True


def remove_class(s, name):
    m = re.search(r'^class ' + re.escape(name) + r'\b[^{]*\{', s, re.M)
    if not m:
        return s, False
    b = s.find('{', m.start())
    e = match(s, b, '{', '}')
    if e < 0:
        return s, False
    return s[:m.start()] + s[e + 1:].lstrip('\n'), True


try:
    s = open(P, encoding='utf-8').read()
    o = s

    # 1) uc nokta menusunu kaldir
    iu = s.find('onSelected: _menu')
    if iu >= 0:
        st = s.rfind('PopupMenuButton<String>(', 0, iu)
        if st >= 0:
            en = match(s, st + len('PopupMenuButton<String>'), '(', ')')
            if en > iu:
                s = s[:st] + 'const SizedBox.shrink()' + s[en + 1:]
                print('temizlik: uc nokta menusu kaldirildi')
            else:
                print('temizlik: uc nokta blogu eslesmedi')
        else:
            print('temizlik: PopupMenuButton bulunamadi')
    else:
        print('temizlik: uc nokta menusu zaten yok')

    # 2) cizim cubugu cagrilarini kaldir
    n = 0
    pos = 0
    while True:
        m = re.compile(r'(?<!Widget )\b_drawBar\(').search(s, pos)
        if not m:
            break
        pe = match(s, m.end() - 1, '(', ')')
        if pe < 0:
            break
        s = s[:m.start()] + 'const SizedBox.shrink()' + s[pe + 1:]
        pos = m.start() + 5
        n += 1
    print('temizlik: cizim cubugu cagrisi kaldirildi:', n)

    # 3) kullanilmayan kalem arayuzu kodunu sil (baska yerden cagrilmayanlar)
    names = ['_drawBar', '_drawBarOld', '_penToolEvent', '_barTop', '_navSeg', '_miniBtn', '_seg', '_dot',
             '_optRow', '_hintLine', '_dock', '_dockItem', '_penStyleBar', '_penExtras', '_opSlider',
             '_sizeChip', '_pickCustomColor']
    removed = []
    for _ in range(6):
        changed = False
        for nm in names:
            if nm in removed:
                continue
            s2, ok = remove_member(s, nm)
            if not ok:
                continue
            left = len(re.findall(r'(?<![A-Za-z0-9_])' + re.escape(nm) + r'(?![A-Za-z0-9_])', s2))
            if left == 0:
                s = s2
                removed.append(nm)
                changed = True
        if not changed:
            break
    s2, ok = remove_class(s, '_ToolPainter')
    if ok and '_ToolPainter' not in s2:
        s = s2
        removed.append('_ToolPainter')
    print('temizlik: silinen kalem kodu:', ', '.join(removed))
    if s != o:
        open(P, 'w', encoding='utf-8').write(s)
except Exception as e:
    print('temizlik atlandi:', e)
