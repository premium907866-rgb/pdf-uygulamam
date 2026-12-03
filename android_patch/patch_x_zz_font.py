# Plus Jakarta Sans yazi tipini indirir, pubspec'e ve temaya ekler. Indirme basarisiz olursa hicbir sey degismez. Tolerant.
import os
import sys
import urllib.request

L = sys.argv[1]
ROOT = os.path.normpath(os.path.join(L, '..'))
FONT_DIR = os.path.join(ROOT, 'assets', 'fonts')

WEIGHTS = [('Regular', 400), ('Medium', 500), ('SemiBold', 600), ('Bold', 700), ('ExtraBold', 800)]
URLS = [
    'https://raw.githubusercontent.com/tokotype/PlusJakartaSans/master/fonts/ttf/PlusJakartaSans-%s.ttf',
    'https://github.com/tokotype/PlusJakartaSans/raw/master/fonts/ttf/PlusJakartaSans-%s.ttf',
    'https://cdn.jsdelivr.net/gh/tokotype/PlusJakartaSans@master/fonts/ttf/PlusJakartaSans-%s.ttf',
]


def fetch(name):
    for u in URLS:
        try:
            req = urllib.request.Request(u % name, headers={'User-Agent': 'Mozilla/5.0'})
            data = urllib.request.urlopen(req, timeout=40).read()
            if len(data) > 20000 and data[:4] in (b'\x00\x01\x00\x00', b'OTTO', b'true'):
                return data
        except Exception:
            continue
    return None


try:
    os.makedirs(FONT_DIR, exist_ok=True)
    got = []
    for name, w in WEIGHTS:
        data = fetch(name)
        if data:
            fn = 'PlusJakartaSans-%s.ttf' % name
            open(os.path.join(FONT_DIR, fn), 'wb').write(data)
            got.append((fn, w))
    print('yazi tipi: indirilen agirlik sayisi', len(got))
    # En az Regular ve Bold olmadan uygulama (kalin yazilar bozulur)
    have = {w for _, w in got}
    if not (400 in have and 700 in have):
        for fn, _ in got:
            try:
                os.remove(os.path.join(FONT_DIR, fn))
            except OSError:
                pass
        print('yazi tipi: yetersiz, atlandi')
        sys.exit(0)

    pp = os.path.join(ROOT, 'pubspec.yaml')
    s = open(pp, encoding='utf-8').read()
    if 'PlusJakartaSans' not in s:
        if not s.endswith('\n'):
            s += '\n'
        s += '  fonts:\n    - family: PlusJakartaSans\n      fonts:\n'
        for fn, w in got:
            s += '        - asset: assets/fonts/%s\n          weight: %d\n' % (fn, w)
        open(pp, 'w', encoding='utf-8').write(s)

    tp = os.path.join(L, 'app_theme.dart')
    t = open(tp, encoding='utf-8').read()
    old = '      useMaterial3: true,\n      brightness: b,\n'
    if t.count(old) == 1 and "fontFamily: 'PlusJakartaSans'" not in t:
        t = t.replace(old, old + "      fontFamily: 'PlusJakartaSans',\n")
        open(tp, 'w', encoding='utf-8').write(t)
        print('yazi tipi: temaya eklendi')
    else:
        print('yazi tipi: tema satiri bulunamadi')
except SystemExit:
    raise
except Exception as e:
    print('yazi tipi atlandi:', e)
