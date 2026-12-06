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
            print(tag, ': isaret yok ->', a[:70].replace('\n', ' '))
            return
    for a, b in pairs:
        s = s.replace(a, b, 1)
    open(p, 'w', encoding='utf-8').write(s)
    print(tag, ': tamam')


edit('recent_store.dart', [
    ('  static Future<void> remove(String path) async {', '  static Future<void> remove(String path, {bool deleteCopy = false}) async {'),
    ('      if (path.startsWith(rdir)) {\n        try {\n          await File(path).delete();', '      if (deleteCopy && path.startsWith(rdir)) {\n        try {\n          await File(path).delete();'),
    ('        if (e.path.startsWith(rdir)) {\n          try {\n            await File(e.path).delete();\n          } catch (_) {}\n        }\n', ''),
    ('        if (old.path.startsWith(rdir)) {\n          try {\n            await File(old.path).delete();\n          } catch (_) {}\n        }\n', ''),
], 'gecmis guvenli')

edit('big_viewer.dart', [
    ("  Future<void> _menu(String v) async {\n    if (v == 'jump') {",
     "  Future<void> _menu(String v) async {\n    if (_dirty && (v == 'share' || v == 'print' || v == 'saveas')) {\n      _snack('Çizimler henüz kaydedilmedi; çıktıya dahil olmaz. Önce ✓ Kaydet.');\n      return;\n    }\n    if (v == 'jump') {"),
], 'kaydedilmemis uyari')
