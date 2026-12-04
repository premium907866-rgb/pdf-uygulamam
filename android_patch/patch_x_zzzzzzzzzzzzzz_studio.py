# Arac Studyosu: eski dialog tabanli araclari yeni ekranlara yonlendirir. Tolerant: eksik adim varsa dosya degismez.
import os
import sys

P = os.path.join(sys.argv[1], 'tools_screen.dart')
try:
    s = open(P, encoding='utf-8').read()
    imp = "import 'pro_viewer.dart' show ProPdfViewerScreen;"
    if s.count(imp) != 1:
        print('studyo: import bulunamadi')
        raise SystemExit
    routes = {
        '_mergePdfs': 'const MergeStudioScreen()',
        '_splitPdf': 'const SplitStudioScreen()',
        '_compressPdf': 'const CompressStudioScreen()',
        '_lockPdf': 'const LockStudioScreen()',
        '_unlockPdf': 'const LockStudioScreen(unlock: true)',
    }
    for name, screen in routes.items():
        head = '  Future<void> ' + name + '() async {\n'
        if s.count(head) != 1:
            print('studyo: bulunamadi ->', name)
            raise SystemExit
        i = s.find(head)
        j = s.find('\n  }\n', i)
        if j < 0:
            print('studyo: sonu bulunamadi ->', name)
            raise SystemExit
        body = head + '    await Navigator.push(context, MaterialPageRoute(builder: (_) => ' + screen + '));\n  }\n'
        s = s[:i] + body + s[j + len('\n  }\n'):]
    for old, new in (('const TrashScreen()', 'const StudioTrashScreen()'),
                     ('const FileManagerScreen()', 'const StudioFilesScreen()')):
        if s.count(old) != 1:
            print('studyo: bulunamadi ->', old)
            raise SystemExit
        s = s.replace(old, new)
    s = s.replace(imp, imp + "\nimport 'tool_studio.dart';")
    open(P, 'w', encoding='utf-8').write(s)
    print('studyo: tamam')
except SystemExit:
    print('studyo: dosya degismedi')
except Exception as e:
    print('studyo atlandi:', e)
