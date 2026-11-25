# Ana ekran: dosya secildikten sonra hazirlanirken bekleme gostergesi. Tolerant.
import os
import sys

P = os.path.join(sys.argv[1], 'home_page.dart')
try:
    s = open(P, encoding='utf-8').read()
    old = "      final adopted = await RecentStore.adopt(File(path), picked.name);\n      if (!mounted) return;\n"
    assert s.count(old) == 1
    s = s.replace(old,
                  "      if (mounted) setState(() => _loading = true);\n"
                  "      final adopted = await RecentStore.adopt(File(path), picked.name);\n"
                  "      if (!mounted) return;\n"
                  "      setState(() => _loading = false);\n")
    open(P, 'w', encoding='utf-8').write(s)
    print('ana ekran: hazirlanirken gosterge eklendi')
except Exception as e:
    print('ana ekran gosterge atlandi:', e)
