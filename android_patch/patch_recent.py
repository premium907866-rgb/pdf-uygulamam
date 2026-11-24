# 'Son Kullanilanlar' = acilan her PDF (Drive/indirilenler dahil) + bulut dosyasini akisla indirme.
# Her adim bagimsizdir; tutmayan adim atlanir.
import os
import sys

LIB = sys.argv[1]


def rd(n):
    return open(os.path.join(LIB, n), encoding='utf-8').read()


def wr(n, s):
    open(os.path.join(LIB, n), 'w', encoding='utf-8').write(s)


# ---------------- home_page.dart ----------------
try:
    s = rd('home_page.dart')
    if 'recent_store.dart' in s:
        print('home zaten yamali')
    else:
        def rep(old, new):
            global s
            assert s.count(old) == 1, old[:60]
            s = s.replace(old, new)

        rep("import 'open_handler.dart';\n",
            "import 'open_handler.dart';\nimport 'recent_store.dart';\n")
        rep("  bool _loading = false;\n",
            "  bool _loading = false;\n  double? _dl;\n  List<_PdfInfo> _recents = [];\n")
        rep("  Future<void> _refreshLibrary() async {\n    try {\n",
            """  Future<void> _loadRecents() async {
    try {
      final list = await RecentStore.load();
      final infos = <_PdfInfo>[];
      for (final e in list) {
        infos.add(_PdfInfo(File(e.path), e.name, e.size,
            DateTime.fromMillisecondsSinceEpoch(e.ms)));
      }
      if (mounted) setState(() => _recents = infos);
    } catch (_) {}
  }

  Future<void> _refreshLibrary() async {
    _loadRecents();
    try {
""")
        # Disaridan secilen PDF: kalici kopyaya al ve onu ac.
        rep("""      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ProPdfViewerScreen(
            title: picked.name,
            displayFile: File(path),
""",
            """      final adopted = await RecentStore.adopt(File(path), picked.name);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ProPdfViewerScreen(
            title: picked.name,
            displayFile: adopted,
""")
        # Yolu olmayan (Drive vb.) dosya: RAM'e almadan akisla diske, ilerlemeyle.
        rep("""      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() => _loading = false);
      await _openViewer(bytes, picked.name);
""",
            """      final got = await RecentStore.materialize(picked, (v) {
        if (mounted) setState(() => _dl = v);
      });
      if (!mounted) return;
      setState(() {
        _loading = false;
        _dl = null;
      });
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ProPdfViewerScreen(
            title: picked.name,
            displayFile: got,
          ),
        ),
      );
      await _refreshLibrary();
""")
        rep("""          if (_loading)
            Container(
              color: Colors.black38,
              child: const Center(child: CircularProgressIndicator()),
            ),
""",
            """          if (_loading)
            Container(
              color: Colors.black38,
              child: Center(
                child: _dl == null
                    ? const CircularProgressIndicator()
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 220,
                            child: LinearProgressIndicator(value: _dl),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Dosya alınıyor… %${((_dl ?? 0) * 100).round()}',
                            style: const TextStyle(color: Colors.white),
                          ),
                        ],
                      ),
              ),
            ),
""")
        wr('home_page.dart', s)
        print('home: ilerleme + kalici kopya + son kullanilanlar kaynagi')
        # Son Kullanilanlar sekmesi (patch_ui'dan sonra var olur).
        s = rd('home_page.dart')
        old = "if (_tab == 1) base = _files.take(10).toList();"
        if s.count(old) == 1:
            s = s.replace(
                old,
                "if (_tab == 1) base = _recents.isNotEmpty ? _recents : _files.take(10).toList();")
            wr('home_page.dart', s)
            print('home: son kullanilanlar sekmesi gercek gecmise baglandi')
        else:
            print('son kullanilanlar sekmesi satiri bulunamadi')
except Exception as e:
    print('home atlandi:', e)

# ---------------- open_handler.dart ----------------
try:
    s = rd('open_handler.dart')
    if 'recent_store.dart' in s:
        print('open_handler zaten yamali')
    else:
        old = """        if (!context.mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProPdfViewerScreen(
              title: name,
              displayFile: File(path),
"""
        new = """        final adopted = await RecentStore.adopt(File(path), name);
        if (!context.mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProPdfViewerScreen(
              title: name,
              displayFile: adopted,
"""
        assert s.count(old) == 1
        s = s.replace(old, new)
        imp = "import 'pro_viewer.dart' show ProPdfViewerScreen;\n"
        assert s.count(imp) == 1
        s = s.replace(imp, imp + "import 'recent_store.dart';\n")
        wr('open_handler.dart', s)
        print('open_handler: kalici kopya eklendi')
except Exception as e:
    print('open_handler atlandi:', e)
