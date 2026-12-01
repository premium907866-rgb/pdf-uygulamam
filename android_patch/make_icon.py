import sys, os, re
from PIL import Image, ImageChops

proj = sys.argv[1] if len(sys.argv) > 1 else '.'
src = os.path.join(proj, 'file_00000000e7d081fd8888a6f87dd0bba6.png')
im = Image.open(src).convert('RGBA')
W, H = im.size
a = im.split()[3]

def avg(px):
    n = len(px)
    return tuple(int(sum(p[i] for p in px) / n) for i in range(3))

if a.getextrema()[0] < 200:
    bbox = a.point(lambda v: 255 if v > 24 else 0).getbbox() or (0, 0, W, H)
    c = im.crop(bbox)
    cw, ch = c.size
    ins = max(2, int(min(cw, ch) * 0.08))
    pts = [(ins, ins), (cw - ins - 1, ins), (ins, ch - ins - 1), (cw - ins - 1, ch - ins - 1)]
    bg = avg([c.getpixel(p)[:3] for p in pts])
else:
    rgb = im.convert('RGB')
    corner = avg([rgb.getpixel(p) for p in [(3, 3), (W - 4, 3), (3, H - 4), (W - 4, H - 4)]])
    diff = ImageChops.difference(rgb, Image.new('RGB', (W, H), corner)).convert('L')
    bbox = diff.point(lambda v: 255 if v > 40 else 0).getbbox() or (0, 0, W, H)
    c = im.crop(bbox)
    bg = corner

cw, ch = c.size
s = max(cw, ch)
sq = Image.new('RGBA', (s, s), bg + (255,))
sq.paste(c, ((s - cw) // 2, (s - ch) // 2), c)

N = 1024
def place(canvas, frac):
    t = int(N * frac)
    r = sq.resize((t, t), Image.LANCZOS)
    canvas.paste(r, ((N - t) // 2, (N - t) // 2), r)
    return canvas

legacy = place(Image.new('RGBA', (N, N), bg + (255,)), 0.84)
fg = place(Image.new('RGBA', (N, N), (0, 0, 0, 0)), 0.62)
legacy.save(os.path.join(proj, 'icon_legacy.png'))
fg.save(os.path.join(proj, 'icon_fg.png'))
hexbg = '#%02X%02X%02X' % bg

p = os.path.join(proj, 'pubspec.yaml')
t = open(p, encoding='utf-8').read()
t = re.sub(r'image_path:.*', 'image_path: "icon_legacy.png"', t)
t = re.sub(r'adaptive_icon_background:.*', 'adaptive_icon_background: "%s"' % hexbg, t)
t = re.sub(r'adaptive_icon_foreground:.*', 'adaptive_icon_foreground: "icon_fg.png"', t)
t = re.sub(r'adaptive_icon_foreground_inset:.*', 'adaptive_icon_foreground_inset: 0', t)
open(p, 'w', encoding='utf-8').write(t)
print('icon ok', bbox, hexbg)
