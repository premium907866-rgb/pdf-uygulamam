import sys
s = open(sys.argv[1], encoding='utf-8').read()
ok = True


def rep(a, b):
    global s, ok
    if s.count(a) != 1:
        print('BULUNAMADI', a[:60].replace('\n', ' '))
        ok = False
        return
    s = s.replace(a, b)


rep("import 'dart:io';\n", "import 'dart:convert' show base64Decode;\nimport 'dart:io';\n")
rep("import 'app_settings.dart';\n", "import 'app_settings.dart';\nimport 'premium_badge_data.dart';\n")
a = s.find("          GestureDetector(\n            onTap: _premSheet,")
e = s.find("\n        ],\n      ),\n    );\n  }\n\n  void _premSheet")
if a < 0 or e < 0 or e < a:
    print('BULUNAMADI rozet blogu')
    ok = False
else:
    s = s[:a] + """          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.memory(base64Decode(kPremiumBadgeB64.replaceAll(RegExp(r'\\s+'), '')), height: 36, fit: BoxFit.contain, gaplessPlayback: true),
          ),""" + s[e:]
if not ok:
    print('HATA')
    sys.exit(0)
open(sys.argv[2], 'w', encoding='utf-8').write(s)
print('OK')
