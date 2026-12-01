# Ana ekran dosya menusune 'Sayfa ekle' ekler. Tolerant.
import os
import re
import sys

P = os.path.join(sys.argv[1], 'home_page.dart')
try:
    s = open(P, encoding='utf-8').read()
    assert 'add_pages.dart' not in s
    a = "} else if (action == 'rename') {"
    assert s.count(a) == 1
    s = s.replace(a, "} else if (action == 'addpages') {\n              await AddPages.show(context, info.file);\n              await _refreshLibrary();\n            } else if (action == 'rename') {")
    pat = re.compile(r"(PopupMenuItem\(value: 'share',[^\n]*\n)")
    assert len(pat.findall(s)) == 1
    s = pat.sub(lambda m: m.group(1) + "            const PopupMenuItem(value: 'addpages', child: Text('Sayfa ekle…')),\n", s)
    imp = "import 'open_handler.dart';\n"
    assert s.count(imp) == 1
    s = s.replace(imp, imp + "import 'add_pages.dart';\n")
    open(P, 'w', encoding='utf-8').write(s)
    print('ana ekran: sayfa ekle eklendi')
except Exception as e:
    print('sayfa ekle atlandi:', e)
