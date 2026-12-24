import os, re, sys
from PIL import Image, ImageDraw

# Uygulama simgesi: mavi zemin, katli sayfa ve kalem izi.
N = 1024
C0, C1 = (0x45, 0x74, 0xFF), (0x22, 0x40, 0xB8)


def gradient(view):
    # Capraz renk gecisi, ortadaki gorunen "view" karesine gore.
    m = 256
    im = Image.new('RGB', (m, m))
    px = im.load()
    off = (1 - view) / 2
    for y in range(m):
        for x in range(m):
            t = (((x + 0.5) / m - off) / view + ((y + 0.5) / m - off) / view) / 2
            t = min(1.0, max(0.0, t))
            px[x, y] = tuple(round(a + (b - a) * t) for a, b in zip(C0, C1))
    return im.resize((N, N), Image.BICUBIC)


def curve(a, b, c, d, n=80):
    # Bezier egrisi noktalari
    out = []
    for i in range(n + 1):
        t = i / n
        u = 1 - t
        out.append(tuple(u * u * u * a[k] + 3 * u * u * t * b[k] + 3 * u * t * t * c[k] + t * t * t * d[k] for k in (0, 1)))
    return out


def arc(a, corner, b):
    # Yuvarlak kose
    k = 0.5523
    c1 = tuple(a[i] + (corner[i] - a[i]) * k for i in (0, 1))
    c2 = tuple(b[i] + (corner[i] - b[i]) * k for i in (0, 1))
    return curve(a, c1, c2, b, 30)


def drawing():
    q = 4
    im = Image.new('RGBA', (N * q, N * q), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    def big(pts):
        return [(x * q, y * q) for x, y in pts]

    page = [(312, 232), (598, 232), (744, 378)]
    page += arc((744, 760), (744, 802), (702, 802))
    page += arc((312, 802), (270, 802), (270, 760))
    page += arc((270, 274), (270, 232), (312, 232))
    d.polygon(big(page), fill=(255, 255, 255, 255))
    fold = [(598, 232), (598, 342)] + arc((598, 342), (598, 378), (634, 378)) + [(744, 378)]
    d.polygon(big(fold), fill=(0xB9, 0xCB, 0xFF, 255))
    line = curve((354, 650), (404, 560), (462, 522), (482, 556))
    line += curve((482, 556), (502, 590), (454, 648), (498, 650))
    line += curve((498, 650), (542, 652), (568, 566), (670, 558))
    ink = (0x24, 0x48, 0xC9, 255)
    for x, y in line:
        d.ellipse(big([(x - 22, y - 22), (x + 22, y + 22)]), fill=ink)
    d.line(big(line), fill=ink, width=44 * q)
    return im.resize((N, N), Image.LANCZOS)


proj = sys.argv[1] if len(sys.argv) > 1 else '.'
art = drawing()

# Android uyarlanabilir simge: telefon ortadaki 72/108 kismi gosterir.
view = 72 / 108
gradient(view).save(os.path.join(proj, 'icon_bg.png'))
t = round(N * view)
fg = Image.new('RGBA', (N, N), (0, 0, 0, 0))
fg.paste(art.resize((t, t), Image.LANCZOS), ((N - t) // 2, (N - t) // 2))
fg.save(os.path.join(proj, 'icon_fg.png'))

# Eski Android icin yuvarlak kare
legacy = gradient(1.0).convert('RGBA')
legacy.alpha_composite(art)
mask = Image.new('L', (N, N), 0)
ImageDraw.Draw(mask).rounded_rectangle((0, 0, N - 1, N - 1), radius=int(N * 0.23), fill=255)
legacy.putalpha(mask)
legacy.save(os.path.join(proj, 'icon_legacy.png'))

p = os.path.join(proj, 'pubspec.yaml')
s = open(p, encoding='utf-8').read()
s = re.sub(r'image_path:.*', 'image_path: "icon_legacy.png"', s)
s = re.sub(r'adaptive_icon_background:.*', 'adaptive_icon_background: "icon_bg.png"', s)
s = re.sub(r'adaptive_icon_foreground:.*', 'adaptive_icon_foreground: "icon_fg.png"', s)
s = re.sub(r'adaptive_icon_foreground_inset:.*', 'adaptive_icon_foreground_inset: 0', s)
open(p, 'w', encoding='utf-8').write(s)
print('icon ok')
