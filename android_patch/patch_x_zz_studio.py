# + panelinde 'Slayt Olustur' ve 'Belge Yaz' girisleri. Tolerant.
import os
import sys

P = os.path.join(sys.argv[1], 'create_hub.dart')


def one(s, old, new):
    assert s.count(old) == 1, old[:70]
    return s.replace(old, new)


try:
    s = open(P, encoding='utf-8').read()
    assert 'slide_editor.dart' not in s
    s = one(s, "      ('doc', 'Belge Aç', Icons.description_outlined),\n",
            "      ('slides', 'Slayt Oluştur', Icons.slideshow),\n"
            "      ('wdoc', 'Belge Yaz', Icons.article_outlined),\n"
            "      ('doc', 'Belge Aç', Icons.description_outlined),\n")
    s = one(s, "        case 'doc':\n          await _openDoc(context);\n",
            "        case 'slides':\n"
            "          await Navigator.push(context, MaterialPageRoute(builder: (_) => const SlideEditorScreen()));\n"
            "        case 'wdoc':\n"
            "          await Navigator.push(context, MaterialPageRoute(builder: (_) => const DocEditorScreen()));\n"
            "        case 'doc':\n          await _openDoc(context);\n")
    imp = "import 'open_handler.dart';\n"
    s = one(s, imp, imp + "import 'slide_editor.dart';\nimport 'doc_editor.dart';\n")
    open(P, 'w', encoding='utf-8').write(s)
    print('+ paneli: Slayt ve Belge eklendi')
except Exception as e:
    print('+ paneli studıo atlandi:', e)
