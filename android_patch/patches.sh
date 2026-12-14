#!/bin/bash
python3 - <<'PYEOF'
L='build_proj/lib/'
def apply(fn, edits):
    p=L+fn
    s=open(p,encoding='utf-8').read()
    for i,(old,new) in enumerate(edits):
        c=s.count(old)
        if c!=1:
            print('BULUNAMADI',fn,i,c); return
    for old,new in edits:
        s=s.replace(old,new,1)
    open(p,'w',encoding='utf-8').write(s)
    print('uygulandi',fn)

apply('big_viewer.dart',[
("  bool _srCase = false;\n","  bool _srCase = false;\n  bool _srWord = false;\n  bool _tbBottom = false;\n"),
("    _searcher.startTextSearch(\n      q,\n",
 """    final bs = String.fromCharCode(92);
    final Pattern pat = _srWord
        ? RegExp(
            '(?<![${bs}p{L}${bs}p{N}_])${RegExp.escape(q)}(?![${bs}p{L}${bs}p{N}_])',
            caseSensitive: _srCase,
            unicode: true,
          )
        : q;
    _searcher.startTextSearch(
      pat,
"""),
("icon: Icon(Icons.tune_rounded, size: 21, color: _srCase ? AppTheme.accent(context) : null),",
 "icon: Icon(Icons.tune_rounded, size: 21, color: (_srCase || _srWord) ? AppTheme.accent(context) : null),"),
("                onSelected: (_) {\n                  setState(() => _srCase = !_srCase);\n",
 "                onSelected: (v) {\n                  setState(() {\n                    if (v == 1) {\n                      _srWord = !_srWord;\n                    } else {\n                      _srCase = !_srCase;\n                    }\n                  });\n"),
("                  CheckedPopupMenuItem<int>(value: 0, checked: _srCase, child: const Text('Büyük/küçük harf duyarlı')),\n",
 "                  CheckedPopupMenuItem<int>(value: 0, checked: _srCase, child: const Text('Büyük/küçük harf duyarlı')),\n                  CheckedPopupMenuItem<int>(value: 1, checked: _srWord, child: const Text('Tam kelime')),\n"),
("    final n = int.tryParse((value ?? '').trim());\n    if (n != null) await _go(n);",
 """    final n = int.tryParse((value ?? '').trim());
    if (n != null) {
      final prev = _page.value;
      await _go(n);
      if (!mounted || prev == _page.value) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Sayfa $prev konumundan geldin'),
          action: SnackBarAction(label: 'Geri dön', onPressed: () => _go(prev)),
        ),
      );
    }"""),
("        } else if (n.startsWith('CizgiStil:')) {",
 "        } else if (n.startsWith('CubukKonum:')) {\n          setState(() => _tbBottom = n.endsWith('1'));\n        } else if (n.startsWith('CizgiStil:')) {"),
("            Positioned(\n              top: 0,\n              left: 0,\n              right: 0,\n              child: IgnorePointer(\n                ignoring: _fs,\n                child: AnimatedSlide(\n                  offset: _fs ? const Offset(0, -1.3) : Offset.zero,",
 "            Positioned(\n              top: (_tool != _Tool.off && !_searchOpen && _tbBottom) ? null : 0,\n              bottom: (_tool != _Tool.off && !_searchOpen && _tbBottom) ? MediaQuery.of(context).padding.bottom : null,\n              left: 0,\n              right: 0,\n              child: IgnorePointer(\n                ignoring: _fs,\n                child: AnimatedSlide(\n                  offset: _fs ? Offset(0, (_tool != _Tool.off && !_searchOpen && _tbBottom) ? 1.3 : -1.3) : Offset.zero,"),
])

apply('pdf_pen_toolbar.dart',[
("  bool _eBack = false;\n","  bool _eBack = false;\n  bool _bottom = false;\n"),
("    _eBack = m['eback'] == true;\n","    _eBack = m['eback'] == true;\n    _bottom = m['bottom'] == true;\n"),
("        'eback': _eBack,\n","        'eback': _eBack,\n        'bottom': _bottom,\n"),
("      t('UcSekli:$_tip');\n","      t('UcSekli:$_tip');\n      t('CubukKonum:${_bottom ? 1 : 0}');\n"),
("              const SizedBox(height: 8),\n            ],\n          ),\n        ),\n      ),\n    );\n  }\n\n  Widget _qDot(",
 """              ListTile(
                title: const Text('Çubuğu altta göster'),
                trailing: Icon(_bottom ? Icons.toggle_on_rounded : Icons.toggle_off_rounded, size: 36, color: _bottom ? AppTheme.accent(ctx) : AppTheme.sub(ctx)),
                onTap: () {
                  set(() {});
                  setState(() => _bottom = !_bottom);
                  widget.onToolChanged?.call('CubukKonum:${_bottom ? 1 : 0}');
                  _persist();
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _qDot("""),
])

apply('page_add.dart',[
("  static void _paper(sf.PdfPage page, double w, double h, int kind) {",
 """  // Hizli not: ad, sablon sormadan cizgili bos defter.
  static Future<Uint8List> quickNote() async {
    final doc = sf.PdfDocument();
    try {
      doc.pageSettings.size = sf.PdfPageSize.a4;
      doc.pageSettings.margins.all = 0;
      for (var i = 0; i < 3; i++) {
        final page = doc.pages.add();
        final sz = page.getClientSize();
        _paper(page, sz.width, sz.height, 1);
      }
      return Uint8List.fromList(await doc.save());
    } finally {
      doc.dispose();
    }
  }

  static void _paper(sf.PdfPage page, double w, double h, int kind) {"""),
])

apply('files_screen.dart',[
("import 'open_handler.dart';\n","import 'open_handler.dart';\nimport 'page_add.dart';\n"),
("  Future<void> _import() async {",
 """  Future<void> _quickNote() async {
    try {
      final bytes = await PageAdd.quickNote();
      final n = DateTime.now();
      String t(int v) => v.toString().padLeft(2, '0');
      final name = 'Defter Hızlı Not ${n.day}.${n.month} ${t(n.hour)}.${t(n.minute)}.pdf';
      final saved = await PdfService.saveBytesToLibrary(bytes, name);
      final f = _folder != null ? await _moveFile(saved, _folder!) : saved;
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => BigPdfViewerScreen(file: f, title: name)));
      await _load();
    } catch (e) {
      if (mounted) _snack('Hızlı not açılamadı: $e');
    }
  }

  Future<void> _import() async {"""),
("                    if (v == 'folder') {\n                      await _newFolder();\n                    } else if (v == 'doc') {",
 "                    if (v == 'quick') {\n                      await _quickNote();\n                    } else if (v == 'folder') {\n                      await _newFolder();\n                    } else if (v == 'doc') {"),
("                    PopupMenuItem(value: 'folder', child: Text('Yeni klasör')),\n",
 "                    PopupMenuItem(value: 'quick', child: Text('Hızlı not')),\n                    PopupMenuItem(value: 'folder', child: Text('Yeni klasör')),\n"),
])
PYEOF
echo yama tamam
