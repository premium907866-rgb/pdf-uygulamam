# Hizli okuyucu: kaydirma yonunde 2 ekran boyu onceden hazirlama + 160 MB goruntu onbellegi.
import sys

p = sys.argv[1]
s = open(p, encoding='utf-8').read()
old = "                    interactionEndFrictionCoefficient: 0.008,\n"
assert s.count(old) == 1, 'Yama yeri bulunamadi'
s = s.replace(
    old,
    old
    + "                    verticalCacheExtent: 2.0,\n"
    + "                    horizontalCacheExtent: 1.0,\n"
    + "                    maxImageBytesCachedOnMemory: 160 * 1024 * 1024,\n",
)
open(p, 'w', encoding='utf-8').write(s)
print('prefetch ayarlandi')
