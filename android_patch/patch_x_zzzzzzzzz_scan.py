# Belge tarayici: eski ekran yerine ScanStudioScreen. Tolerant.
import os
import sys

P = os.path.join(sys.argv[1], 'camscanner_tool.dart')
try:
    s = open(P, encoding='utf-8').read()
    oks = []

    def rep(old, new, label):
        global s
        if s.count(old) != 1:
            print('tarayici: bulunamadi ->', label)
            oks.append(False)
            return
        s = s.replace(old, new)
        oks.append(True)

    rep("import 'main.dart' show PdfService;", "import 'main.dart' show PdfService;\nimport 'scan_studio.dart';", 'import')
    rep('    super.initState();\n    _initPages();\n  }',
        '    super.initState();\n  }', 'baslangic')
    rep('  @override\n  Widget build(BuildContext context) {\n    return Scaffold(\n      backgroundColor: Colors.black,\n      appBar: AppBar(\n        backgroundColor: Colors.black,',
        '  @override\n  Widget build(BuildContext context) {\n    return ScanStudioScreen(initialPhotos: widget.initialPhotos);\n  }\n\n  // ignore: unused_element\n  Widget _oldBuild(BuildContext context) {\n    return Scaffold(\n      backgroundColor: Colors.black,\n      appBar: AppBar(\n        backgroundColor: Colors.black,', 'ekran')
    if all(oks) and len(oks) == 3:
        open(P, 'w', encoding='utf-8').write(s)
        print('tarayici: tamam')
    else:
        print('tarayici: eksik adim, dosya degismedi')
except Exception as e:
    print('tarayici atlandi:', e)
