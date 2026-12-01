# + paneli: Belge Yaz artik Pro surum (sablonlar, bicimlendirme, tablo, taslaklar). Tolerant.
import os
import sys

P = os.path.join(sys.argv[1], 'create_hub.dart')


def one(s, old, new):
    assert s.count(old) == 1, old[:70]
    return s.replace(old, new)


try:
    s = open(P, encoding='utf-8').read()
    assert 'doc_pro.dart' not in s
    s = one(s, 'const DocEditorScreen()', 'const DocProScreen()')
    s = one(s, "      ('wdoc', 'Belge Yaz', Icons.article_outlined),\n",
            "      ('wdoc', 'Belge Yaz', Icons.article_outlined),\n      ('drafts', 'Taslaklarım', Icons.folder_special_outlined),\n")
    s = one(s, "        case 'wdoc':\n",
            "        case 'drafts':\n          await Navigator.push(context, MaterialPageRoute(builder: (_) => const DraftsScreen()));\n        case 'wdoc':\n")
    imp = "import 'open_handler.dart';\n"
    s = one(s, imp, imp + "import 'doc_pro.dart';\n")
    open(P, 'w', encoding='utf-8').write(s)
    print('+ paneli: Belge Yaz Pro ve Taslaklar eklendi')
except Exception as e:
    print('belge pro atlandi:', e)
