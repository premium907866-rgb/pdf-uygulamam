import os
import sys

L = sys.argv[1]


def edit(name, pairs, tag):
    p = os.path.join(L, name)
    try:
        s = open(p, encoding='utf-8').read()
    except Exception as e:
        print(tag, ': dosya yok', e)
        return
    for a, b in pairs:
        if s.count(a) != 1:
            print(tag, ': isaret yok ->', a[:70].replace('\n', ' '), s.count(a))
            return
    for a, b in pairs:
        s = s.replace(a, b)
    open(p, 'w', encoding='utf-8').write(s)
    print(tag, ': tamam')


edit('pro_viewer.dart', [
    ('Future<void> _reloadViewerWith(Uint8List newBytes, {int? targetPage}) async {\n',
     'Future<void> _reloadViewerWith(Uint8List newBytes, {int? targetPage}) async {\n    if (!mounted) return;\n'),
    ('  Future<void> _saveAsToDevice() async {\n    final latest = await _ensureBytes();\n    await PdfService.saveAsToDevice(latest, _fileName);\n  }',
     '  Future<void> _saveAsToDevice() async {\n    try {\n      final latest = await _ensureBytes();\n      await PdfService.saveAsToDevice(latest, _fileName);\n    } catch (e) {\n      _showSnack(\'Kayıt hatası: $e\');\n    }\n  }'),
], 'goruntuleyici')

edit('scan_studio.dart', [
    ('onPressed: n > 1 ? _delete : null,', 'onPressed: n > 1 && !_busy ? _delete : null,'),
], 'tarama silme')

edit('convert_extra.dart', [
    ("final numRe = RegExp(r'^-?(0|[1-9][0-9]*)([.,][0-9]+)?$');",
     "final numRe = RegExp(r'^-?(0|[1-9][0-9]*)([.,][0-9]{1,2}|[.,][0-9]{4,})?$');"),
], 'excel sayi')
