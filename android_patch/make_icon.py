import sys, os, re
from PIL import Image, ImageFilter, ImageDraw

proj = sys.argv[1] if len(sys.argv) > 1 else '.'
src = os.path.join(proj, 'file_00000000e7d081fd8888a6f87dd0bba6.png')
im = Image.open(src).convert('RGB')
W, H = im.size
print('logo boyutu', W, H)

# Logo, galaksi arka plan icindeki yuvarlak kare ikon. Sadece ic kismi (kose ve beyaz cerceve haric) alinir.
if abs(W / H - 1451 / 1088) < 0.05:
    cx, cy, side = 0.501 * W, 0.502 * H, 0.520 * W
else:
    cx, cy, side = W / 2, H / 2, min(W, H) * 0.62
box = (int(cx - side / 2), int(cy - side / 2), int(cx + side / 2), int(cy + side / 2))
box = (max(0, box[0]), max(0, box[1]), min(W, box[2]), min(H, box[3]))
art = im.crop(box)
s = min(art.size)
art = art.crop((0, 0, s, s)).resize((1024, 1024), Image.LANCZOS)
N = 1024

# Arka plan katmani: ayni resmin buyutulmus ve bulaniklastirilmis hali
bg = art.resize((N * 2, N * 2), Image.LANCZOS).crop((N // 2, N // 2, N // 2 + N, N // 2 + N))
bg = bg.filter(ImageFilter.GaussianBlur(48))
bg.save(os.path.join(proj, 'icon_bg.png'))

# On plan: ikon %74 boyutunda ortada (Android maskesi kenari keser)
fg = Image.new('RGBA', (N, N), (0, 0, 0, 0))
t = int(N * 0.74)
fg.paste(art.resize((t, t), Image.LANCZOS).convert('RGBA'), ((N - t) // 2, (N - t) // 2))
fg.save(os.path.join(proj, 'icon_fg.png'))

# Eski Android icin tam dolu yuvarlak kare
mask = Image.new('L', (N, N), 0)
ImageDraw.Draw(mask).rounded_rectangle((0, 0, N - 1, N - 1), radius=int(N * 0.22), fill=255)
legacy = art.convert('RGBA')
legacy.putalpha(mask)
legacy.save(os.path.join(proj, 'icon_legacy.png'))

p = os.path.join(proj, 'pubspec.yaml')
t = open(p, encoding='utf-8').read()
t = re.sub(r'image_path:.*', 'image_path: "icon_legacy.png"', t)
t = re.sub(r'adaptive_icon_background:.*', 'adaptive_icon_background: "icon_bg.png"', t)
t = re.sub(r'adaptive_icon_foreground:.*', 'adaptive_icon_foreground: "icon_fg.png"', t)
t = re.sub(r'adaptive_icon_foreground_inset:.*', 'adaptive_icon_foreground_inset: 0', t)
open(p, 'w', encoding='utf-8').write(t)
print('icon ok', box)
