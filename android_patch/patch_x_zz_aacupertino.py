# CupertinoPageTransitionsBuilder cupertino kutuphanesindedir; app_theme.dart'a import eklenir. Tolerant.
import os
import sys

P = os.path.join(sys.argv[1], 'app_theme.dart')
try:
    s = open(P, encoding='utf-8').read()
    imp = "import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;\n"
    if imp not in s:
        s = imp + s
        open(P, 'w', encoding='utf-8').write(s)
        print('cupertino importu eklendi')
except Exception as e:
    print('cupertino importu atlandi:', e)
