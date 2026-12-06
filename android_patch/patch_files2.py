import os
import sys

L = sys.argv[1]
N = 'files_screen.dart'
s = open(os.path.join(L, N), encoding='utf-8').read()

METHODS = r"""  Future<void> _deleteSel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Dosyalar silinsin mi?'),
        content: Text('${_selSet.length} dosya silinecek.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Sil')),
        ],
      ),
    );
    if (ok != true) return;
    for (final d in _docs.where((d) => _selSet.contains(d.file.path)).toList()) {
      try {
        if (d.name.toLowerCase().endsWith('.pdf')) {
          await PdfService.deleteSavedPdf(d.file);
        } else {
          await d.file.delete();
        }
      } catch (_) {}
    }
    if (mounted) setState(() => _selSet.clear());
    await _load();
  }

  Future<void> _favSel() async {
    final docs = _docs.where((d) => _selSet.contains(d.file.path)).toList();
    final allFav = docs.isNotEmpty && docs.every(_isFav);
    setState(() {
      for (final d in docs) {
        if (allFav) {
          _favs.remove(d.file.path);
          _favs.remove(d.name);
        } else {
          _favs.add(d.file.path);
        }
      }
      _selSet.clear();
    });
    try {
      await (await _favFile()).writeAsString(jsonEncode(_favs.toList()));
    } catch (_) {}
  }

  void _toggleSel(_Doc d) {
    setState(() {
      if (!_selSet.remove(d.file.path)) _selSet.add(d.file.path);
    });
  }

  Widget _selWrap(_Doc d, Widget row) {
    final on = _selSet.contains(d.file.path);
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onLongPress: () => setState(() => _selSet.add(d.file.path)),
      child: Container(
        color: on ? const Color(0xFFE4ECFF) : null,
        child: Row(
          children: [
            if (_sel)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Icon(on ? Icons.check_circle_rounded : Icons.radio_button_unchecked, color: on ? _blue : Colors.black38),
              ),
            Expanded(child: row),
          ],
        ),
      ),
    );
  }

  Future<String?> _ask(String title, String initial) {"""

SELBAR = r"""            if (_sel)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(color: const Color(0xFFE4ECFF), borderRadius: BorderRadius.circular(18)),
                child: Row(
                  children: [
                    IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _selSet.clear())),
                    Expanded(child: Text('${_selSet.length} seçili', style: const TextStyle(fontWeight: FontWeight.w700))),
                    IconButton(tooltip: 'Favori', icon: const Icon(Icons.star_outline_rounded), onPressed: _favSel),
                    IconButton(tooltip: 'Sil', icon: const Icon(Icons.delete_outline_rounded, color: Colors.red), onPressed: _deleteSel),
                  ],
                ),
              ),
            Row(
              children: [
                if (_folder != null)"""

SORT = r"""                const SizedBox(width: 18),
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  tooltip: 'Sırala',
                  icon: Icon(Icons.sort_rounded, color: txt, size: 27),
                  onSelected: (v) => setState(() => _sort = v),
                  itemBuilder: (_) => [
                    for (final o in const ['Yeni', 'Eski', 'Ad', 'Boyut'])
                      CheckedPopupMenuItem<String>(
                        value: o,
                        checked: _sort == o,
                        child: Text(o == 'Yeni' ? 'En yeni' : (o == 'Eski' ? 'En eski' : (o == 'Ad' ? 'Ada göre' : 'Boyuta göre'))),
                      ),
                  ],
                ),
                const SizedBox(width: 18),
                InkWell(
                  onTap: _newFolder,"""

SORTCODE = r"""    if (q.isNotEmpty) list = list.where((d) => d.name.toLowerCase().contains(q)).toList();
    if (_sort == 'Ad') {
      list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    } else if (_sort == 'Boyut') {
      list.sort((a, b) => b.size.compareTo(a.size));
    } else if (_sort == 'Eski') {
      list.sort((a, b) => a.modified.compareTo(b.modified));
    }"""

pairs = [
    ("  static String _sFilter = 'Tümü';\n  static String? _sFolder;\n",
     "  static String _sFilter = 'Tümü';\n  static String? _sFolder;\n  static String _sSort = 'Yeni';\n  static String _sQ = '';\n  String _sort = 'Yeni';\n  final Set<String> _selSet = {};\n  bool get _sel => _selSet.isNotEmpty;\n  final TextEditingController _qc = TextEditingController(text: _sQ);\n"),
    ('    _filter = _sFilter;\n    _folder = _sFolder;\n', '    _filter = _sFilter;\n    _folder = _sFolder;\n    _q = _sQ;\n    _sort = _sSort;\n'),
    ('    _focus.dispose();\n    super.dispose();', '    _focus.dispose();\n    _qc.dispose();\n    super.dispose();'),
    ('    _sFilter = _filter;\n    _sFolder = _folder;\n', '    _sFilter = _filter;\n    _sFolder = _folder;\n    _sSort = _sort;\n    _sQ = _q;\n'),
    ('  Future<String?> _ask(String title, String initial) {', METHODS),
    ('    if (q.isNotEmpty) list = list.where((d) => d.name.toLowerCase().contains(q)).toList();', SORTCODE),
    ('            TextField(\n              focusNode: _focus,', '            TextField(\n              controller: _qc,\n              focusNode: _focus,'),
    ('            Row(\n              children: [\n                if (_folder != null)', SELBAR),
    ('                const SizedBox(width: 18),\n                InkWell(\n                  onTap: _newFolder,', SORT),
    ('              for (final d in list)\n                DocumentRow(\n', '              for (final d in list)\n                _selWrap(\n                  d,\n                  DocumentRow(\n'),
    ('                  onTap: () => _open(d),', '                  onTap: () => _sel ? _toggleSel(d) : _open(d),'),
    ("                  ],\n                ),\n              if (list.isEmpty && !showFolders)", "                  ],\n                  ),\n                ),\n              if (list.isEmpty && !showFolders)"),
]
for a, b in pairs:
    if s.count(a) != 1:
        print('dosyalar2: isaret yok ->', a[:70].replace('\n', ' '))
        sys.exit(0)
for a, b in pairs:
    s = s.replace(a, b, 1)
open(os.path.join(L, N), 'w', encoding='utf-8').write(s)
print('dosyalar2: tamam')
