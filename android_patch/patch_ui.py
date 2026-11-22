# Arayuz duzeltmeleri: metinler, isimler, Araclar sirasi, Ana ekran (+ ve filtreler).
# Her adim bagimsizdir; tutmayan adim atlanir, dosya bozulmaz.
import glob
import os
import sys

LIB = sys.argv[1]


def rd(n):
    return open(os.path.join(LIB, n), encoding='utf-8').read()


def wr(n, s):
    open(os.path.join(LIB, n), 'w', encoding='utf-8').write(s)


# ---------- 1) Metin / isim duzeltmeleri (tum dosyalarda birebir metin) ----------
TEXTS = [
    ("CamScanner & Belge Stüdyosu", "Belge Tarayıcı & Stüdyo"),
    ("CamScanner Belge Tara", "Akıllı Belge Tarayıcı"),
    ("Kutuphanem (", "Kütüphanem ("),
    ("Kayitli PDF ara...", "Kayıtlı PDF ara..."),
    ("Henuz kayitli PDF yok.\\nYukaridaki araclardan baslayabilirsiniz.",
     "Henüz kayıtlı PDF yok.\\nAşağıdaki Araçlar sekmesinden veya + düğmesinden başlayabilirsiniz."),
    ("Henuz kayitli PDF yok.", "Henüz kayıtlı PDF yok."),
    ("'İmzalamak'", "'İmzala'"),
    ("Dosyaları içe aktarın", "Dosya İçe Aktar"),
    ("'Metin düzenleme'", "'Metni Düzelt'"),
    ("PDF\\'ye tara", "Hızlı Tara (Kamera)"),
    ("Resimleri Dışa Aktar", "PDF içindeki Resimleri Çıkar"),
    ("PDF\\'yi resme dönüştür", "PDF → Resim (Sayfalar)"),
    ("Pro İzin Kilidi", "İzin Kilidi (Yazdırma/Kopyalama)"),
    ("'PDF Kilitle'", "'PDF Şifrele'"),
    ("Pro Araçlar (Ücretsiz)", "Gelişmiş PDF Araçları"),
    ("Gelişmiş Dönüştürücüler", "Ek Dönüştürücüler"),
]
for path in glob.glob(os.path.join(LIB, '*.dart')):
    s = open(path, encoding='utf-8').read()
    t = s
    for a, b in TEXTS:
        t = t.replace(a, b)
    if t != s:
        open(path, 'w', encoding='utf-8').write(t)
        print('metin guncellendi:', os.path.basename(path))

# ---------- 2) Araclar ekrani: temel araclar en uste, Pro bolumleri alta ----------
try:
    s = rd('tools_screen.dart')
    OLD = ("              const ProToolsSection(),\n"
           "              const ProConvertersSection(),\n"
           "              const CamScannerSection(),\n")
    assert s.count(OLD) == 1
    s = s.replace(OLD, """              _section('Temel Araçlar', [
                _ToolItem(Icons.call_merge, 'PDF Birleştir', Colors.amber.shade800, _mergePdfs),
                _ToolItem(Icons.compress, 'Sıkıştır', Colors.orange, _compressPdf),
                _ToolItem(Icons.article_outlined, 'PDF\\'den Word\\'e', Colors.red, _pdfToWord),
                _ToolItem(Icons.draw_outlined, 'İmzala', Colors.deepPurple, () => _openForEdit('Araç çubuğundan "İmza Kasası"nı seçin.')),
              ]),
""")
    ANCH = "              _section('Diğer', ["
    assert s.count(ANCH) == 1
    s = s.replace(ANCH, "              const ProConvertersSection(),\n"
                         "              const CamScannerSection(),\n"
                         "              const ProToolsSection(),\n" + ANCH)
    wr('tools_screen.dart', s)
    print('araclar sirasi guncellendi')
except Exception as e:
    print('araclar sirasi atlandi:', e)

# ---------- 3) Ana ekran: + dugmesi, filtre sekmeleri, favoriler ----------
try:
    s = rd('home_page.dart')

    def rep(old, new):
        global s
        assert s.count(old) == 1, old[:50]
        s = s.replace(old, new)

    rep("import 'open_handler.dart';\n",
        "import 'open_handler.dart';\nimport 'tools_screen.dart' show FileManagerScreen;\n")
    rep("  String _filter = '';\n  bool _loading = false;\n",
        "  String _filter = '';\n  bool _loading = false;\n  int _tab = 0;\n  Set<String> _favs = {};\n")
    rep("    _loadTools();\n    _refreshLibrary();\n",
        "    _loadTools();\n    _loadFavs();\n    _refreshLibrary();\n")

    METHODS = """  Future<File> _favFile() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/favorites.json');
  }

  Future<void> _loadFavs() async {
    try {
      final f = await _favFile();
      if (await f.exists()) {
        final data = jsonDecode(await f.readAsString());
        if (data is List && mounted) {
          setState(() => _favs = data.whereType<String>().toSet());
        }
      }
    } catch (_) {}
  }

  Future<void> _toggleFav(_PdfInfo info) async {
    setState(() {
      if (!_favs.add(info.name)) _favs.remove(info.name);
    });
    try {
      final f = await _favFile();
      await f.writeAsString(jsonEncode(_favs.toList()));
    } catch (_) {}
  }

  Future<void> _importToLibrary() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (files.isEmpty) return;
    setState(() => _loading = true);
    try {
      for (final f in files) {
        final bytes = await f.readAsBytes();
        await PdfService.saveBytesToLibrary(bytes, f.name as String);
      }
      _showMsg('${files.length} PDF kütüphaneye aktarıldı.');
      await _refreshLibrary();
    } catch (e) {
      _showMsg('İçe aktarma hatası: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addMenu() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.folder_open),
              title: const Text('PDF Aç'),
              onTap: () => Navigator.pop(ctx, 'open'),
            ),
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: const Text('Belge Aç (Word, Excel, Metin)'),
              onTap: () => Navigator.pop(ctx, 'doc'),
            ),
            ListTile(
              leading: const Icon(Icons.file_download_outlined),
              title: const Text('Kütüphaneye PDF İçe Aktar'),
              onTap: () => Navigator.pop(ctx, 'import'),
            ),
          ],
        ),
      ),
    );
    if (choice == 'open') {
      await _pickAndOpenPdf();
    } else if (choice == 'doc') {
      await _openAnyDoc();
    } else if (choice == 'import') {
      await _importToLibrary();
    }
  }

"""
    rep("  Future<void> _openLast() async {\n", METHODS + "  Future<void> _openLast() async {\n")

    rep("    final filtered =\n        q.isEmpty ? _files : _files.where((f) => f.lower.contains(q)).toList();\n",
        "    var base = _files;\n"
        "    if (_tab == 1) base = _files.take(10).toList();\n"
        "    if (_tab == 2) base = _files.where((f) => _favs.contains(f.name)).toList();\n"
        "    final filtered =\n        q.isEmpty ? base : base.where((f) => f.lower.contains(q)).toList();\n")

    CHIPS = """                        const SizedBox(height: 10),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final e in const ['Tümü', 'Son Kullanılanlar', 'Favoriler', 'Klasörler'].asMap().entries)
                                Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: ChoiceChip(
                                    label: Text(e.value),
                                    selected: _tab == e.key,
                                    onSelected: (_) {
                                      if (e.key == 3) {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(builder: (_) => const FileManagerScreen()),
                                        );
                                      } else {
                                        setState(() => _tab = e.key);
                                      }
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ),
"""
    rep("                          onChanged: (v) => setState(() => _filter = v),\n                        ),\n",
        "                          onChanged: (v) => setState(() => _filter = v),\n                        ),\n" + CHIPS)

    rep("            PopupMenuItem(value: 'share', child: Text('Paylas')),\n",
        "            PopupMenuItem(\n              value: 'fav',\n              child: Text(_favs.contains(info.name) ? 'Favorilerden Çıkar' : 'Favorilere Ekle'),\n            ),\n"
        "            PopupMenuItem(value: 'share', child: Text('Paylaş')),\n")
    rep("            } else if (action == 'rename') {\n",
        "            } else if (action == 'fav') {\n              await _toggleFav(info);\n            } else if (action == 'rename') {\n")
    rep("    return Scaffold(\n      appBar: AppBar(\n        title: const Text('PDF Master'),\n",
        "    return Scaffold(\n      floatingActionButton: FloatingActionButton(\n        onPressed: _addMenu,\n        child: const Icon(Icons.add),\n      ),\n      appBar: AppBar(\n        title: const Text('PDF Master'),\n")
    rep("          itemBuilder: (_) => const [\n", "          itemBuilder: (_) => [\n")
    wr('home_page.dart', s)
    print('ana ekran guncellendi')
except Exception as e:
    print('ana ekran atlandi:', e)

# ---------- 4) Daha ince alt menu ----------
try:
    s = rd('app_main.dart')
    A = "                      backgroundColor: Colors.transparent,\n                      elevation: 0,\n                      selectedIndex: _index,"
    assert s.count(A) == 1
    s = s.replace(A, "                      height: 56,\n" + A)
    s = s.replace("BorderRadius.circular(34)", "BorderRadius.circular(28)")
    wr('app_main.dart', s)
    print('alt menu inceltildi')
except Exception as e:
    print('alt menu atlandi:', e)
