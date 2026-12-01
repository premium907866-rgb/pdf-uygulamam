# Ana ekran dosya menusune 'Disa aktar / Paylas' ekler. Tolerant.
import os
import re
import sys

P = os.path.join(sys.argv[1], 'home_page.dart')
try:
    s = open(P, encoding='utf-8').read()
    assert 'export_sheet.dart' not in s
    a = "} else if (action == 'rename') {"
    assert s.count(a) == 1
    s = s.replace(a, "} else if (action == 'export') {\n              await ExportSheet.show(context, info.file, info.name);\n            } else if (action == 'rename') {")
    pat = re.compile(r"(PopupMenuItem\(value: 'share',[^\n]*\n)")
    assert len(pat.findall(s)) == 1
    s = pat.sub(lambda m: m.group(1) + "            const PopupMenuItem(value: 'export', child: Text('Dışa aktar…')),\n", s)
    imp = "import 'open_handler.dart';\n"
    assert s.count(imp) == 1
    s = s.replace(imp, imp + "import 'export_sheet.dart';\n")
    open(P, 'w', encoding='utf-8').write(s)
    print('ana ekran: disa aktar eklendi')
except Exception as e:
    print('disa aktar atlandi:', e)
