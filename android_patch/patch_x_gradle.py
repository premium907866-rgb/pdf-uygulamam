# ML Kit icin R8 kucultmeyi kapatir (eksik dil siniflari hatasi). Tolerant.
import os
import re
import sys

A = os.path.join(sys.argv[1], '..', 'android', 'app')
done = False
for name, rules in (('build.gradle.kts', ('isMinifyEnabled = false', 'isShrinkResources = false')),
                    ('build.gradle', ('minifyEnabled false', 'shrinkResources false'))):
    p = os.path.join(A, name)
    if not os.path.exists(p):
        continue
    try:
        s = open(p, encoding='utf-8').read()
        if rules[0] in s:
            print('zaten kapali')
            done = True
            break
        pat = re.compile(r'^([ \t]*)release \{', re.M)
        assert len(pat.findall(s)) >= 1
        s = pat.sub(lambda m: m.group(0) + '\n' + m.group(1) + '    ' + rules[0] + '\n' + m.group(1) + '    ' + rules[1], s, count=1)
        open(p, 'w', encoding='utf-8').write(s)
        print('R8 kucultme kapatildi:', name)
        done = True
        break
    except Exception as e:
        print('gradle yamasi atlandi:', e)
if not done:
    print('gradle dosyasi bulunamadi')
