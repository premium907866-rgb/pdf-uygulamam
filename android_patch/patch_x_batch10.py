# Ana ekran: ortadaki + dugmesi kullanildigi icin eski FAB kalkar; resimden PDF ayar ekranina yonlenir;
# Son Kullanilanlar'da 'gecmisten kaldir'. Her grup bagimsiz ve tolerant.
import os
import re
import sys

L = sys.argv[1]
HP = os.path.join(L, 'home_page.dart')
RS = os.path.join(L, 'recent_store.dart')


def edit(path, fn, ok, fail):
    try:
        s = open(path, encoding='utf-8').read()
        s = fn(s)
        open(path, 'w', encoding='utf-8').write(s)
        print(ok)
    except Exception as e:
        print(fail, e)


def g_fab(s):
    pat = re.compile(r"floatingActionButton: FloatingActionButton\(\s*onPressed: _addMenu,\s*child: const Icon\(Icons\.add\),\s*\),\s*")
    assert len(pat.findall(s)) == 1
    return pat.sub('', s)


edit(HP, g_fab, 'ana ekran: eski + dugmesi kaldirildi', 'FAB atlandi:')


def g_img(s):
    assert 'img_pdf.dart' not in s
    old = "      final pdfBytes = await PdfService.imagesToPdf(imageBytesList);\n"
    assert s.count(old) == 1
    s = s.replace(
        old,
        "      if (mounted) setState(() => _loading = false);\n"
        "      final pdfBytes = await ImgPdf.edit(context, imageBytesList);\n"
        "      if (pdfBytes == null) return;\n"
        "      if (mounted) setState(() => _loading = true);\n",
    )
    imp = "import 'open_handler.dart';\n"
    assert s.count(imp) == 1
    return s.replace(imp, imp + "import 'img_pdf.dart';\n")


edit(HP, g_img, 'foto -> PDF: duzen ayar ekrani baglandi', 'foto duzeni atlandi:')


def g_unrecent(s):
    assert "'unrecent'" not in s
    a = "} else if (action == 'rename') {"
    assert s.count(a) == 1
    s = s.replace(
        a,
        "} else if (action == 'unrecent') {\n"
        "              await RecentStore.remove(info.file.path);\n"
        "              await _refreshLibrary();\n"
        "            } else if (action == 'unrecent_all') {\n"
        "              await RecentStore.clearAll();\n"
        "              await _refreshLibrary();\n"
        "            } else if (action == 'rename') {",
    )
    pat = re.compile(r"(PopupMenuItem\(value: 'share',[^\n]*\n)")
    assert len(pat.findall(s)) == 1
    s = pat.sub(
        lambda m: m.group(1)
        + "            if (_tab == 1) const PopupMenuItem(value: 'unrecent', child: Text('Geçmişten kaldır')),\n"
        + "            if (_tab == 1) const PopupMenuItem(value: 'unrecent_all', child: Text('Geçmişi temizle')),\n",
        s,
    )
    return s


edit(HP, g_unrecent, 'son kullanilanlar: gecmisten kaldir eklendi', 'gecmisten kaldir atlandi:')


def g_store(s):
    assert 'clearAll' not in s
    a = "  // Acilan dosyayi listenin basina yazar.\n"
    assert s.count(a) == 1
    add = """  // Tek kaydi gecmisten siler (kutuphane dosyasi silinmez; kopya ise kopya silinir).
  static Future<void> remove(String path) async {
    try {
      final list = await _read();
      list.removeWhere((e) => e.path == path);
      await _write(list);
      final rdir = (await _dir()).path;
      if (path.startsWith(rdir)) {
        try {
          await File(path).delete();
        } catch (_) {}
      }
    } catch (_) {}
  }

  static Future<void> clearAll() async {
    try {
      final list = await _read();
      final rdir = (await _dir()).path;
      for (final e in list) {
        if (e.path.startsWith(rdir)) {
          try {
            await File(e.path).delete();
          } catch (_) {}
        }
      }
      await _write([]);
    } catch (_) {}
  }

"""
    return s.replace(a, add + a)


edit(RS, g_store, 'recent_store: remove/clearAll eklendi', 'recent_store atlandi:')
