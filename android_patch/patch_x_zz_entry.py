# Giris noktasi: eski PdfMasterApp (hep sistem temasi) yerine uygulama ici tema secen PdfMasterShellApp. Tolerant.
import os
import sys

P = os.path.join(sys.argv[1], 'main.dart')
try:
    s = open(P, encoding='utf-8').read()
    a = 'runApp(const PdfMasterApp());'
    b = "import 'app_main.dart' show AppShell;"
    assert s.count(a) == 1, 'runApp bulunamadi'
    assert s.count(b) == 1, 'import bulunamadi'
    s = s.replace(a, 'runApp(const PdfMasterShellApp());')
    s = s.replace(b, "import 'app_main.dart' show AppShell, PdfMasterShellApp;")
    open(P, 'w', encoding='utf-8').write(s)
    print('giris noktasi: PdfMasterShellApp')
except Exception as e:
    print('giris noktasi atlandi:', e)
