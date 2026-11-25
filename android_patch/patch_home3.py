# Ana ekran: dosya secici acilirken ve secildikten sonra hazirlanirken bekleme gostergesi. Tolerant.
import os
import sys

P = os.path.join(sys.argv[1], 'home_page.dart')
s = open(P, encoding='utf-8').read()

try:
    old = "      final adopted = await RecentStore.adopt(File(path), picked.name);\n      if (!mounted) return;\n"
    assert s.count(old) == 1
    s = s.replace(old,
                  "      if (mounted) setState(() => _loading = true);\n"
                  "      final adopted = await RecentStore.adopt(File(path), picked.name);\n"
                  "      if (!mounted) return;\n"
                  "      setState(() => _loading = false);\n")
    print('ana ekran: hazirlanirken gosterge eklendi')
except Exception as e:
    print('ana ekran gosterge atlandi:', e)

# Secici acilir acilmaz bekleme penceresi hazir olsun (uygulamaya donuldugunde hemen gorunur).
try:
    old = "    _picking = true;\n    try {\n      return await FilePicker.pickFile("
    assert s.count(old) == 1
    s = s.replace(old, "    _picking = true;\n    if (mounted) setState(() => _loading = true);\n    try {\n      return await FilePicker.pickFile(")
    print('ana ekran: secici oncesi gosterge hazir')
except Exception as e:
    print('secici oncesi gosterge atlandi:', e)

open(P, 'w', encoding='utf-8').write(s)
