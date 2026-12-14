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
("  int _eraseMode = 0; // 0 cizgi sil, 1 alan sil\n","  int _eraseMode = 0; // 0 cizgi sil, 1 alan sil\n  bool _eraseBack = false;\n  bool _srCase = false;\n"),
("        if (!_erased && _hist.isNotEmpty) _hist.removeLast();\n      case _Tool.off:\n        break;",
 "        if (!_erased && _hist.isNotEmpty) _hist.removeLast();\n        if (_eraseBack) _setTool(_Tool.pen);\n      case _Tool.off:\n        break;"),
("        } else if (n.startsWith('SadeceKalem:')) {",
 "        } else if (n.startsWith('SilgiGeri:')) {\n          setState(() => _eraseBack = n.endsWith('1'));\n        } else if (n == 'SayfaTemizle') {\n          _confirmClearPage();\n        } else if (n.startsWith('SadeceKalem:')) {"),
("      caseInsensitive: true,\n      goToFirstMatch: true,\n      startPageNumber: 1,","      caseInsensitive: !_srCase,\n      goToFirstMatch: true,\n      startPageNumber: 1,"),
("              _hb(Icons.keyboard_arrow_up, 'Önceki sonuç',","""              PopupMenuButton<int>(
                tooltip: 'Arama seçenekleri',
                icon: Icon(Icons.tune_rounded, size: 21, color: _srCase ? AppTheme.accent(context) : null),
                onSelected: (_) {
                  setState(() => _srCase = !_srCase);
                  if (_q.text.trim().isNotEmpty) _runSearch(_q.text);
                },
                itemBuilder: (_) => [
                  CheckedPopupMenuItem<int>(value: 0, checked: _srCase, child: const Text('Büyük/küçük harf duyarlı')),
                ],
              ),
              _hb(Icons.keyboard_arrow_up, 'Önceki sonuç',"""),
])

apply('pdf_pen_toolbar.dart',[
("  bool _sty = false;\n","  bool _sty = false;\n  bool _eBack = false;\n"),
("    _em = ((m['emode'] as num?) ?? 0).toInt().clamp(0, 2).toInt();\n","    _em = ((m['emode'] as num?) ?? 0).toInt().clamp(0, 2).toInt();\n    _eBack = m['eback'] == true;\n"),
("        'emode': _em,\n","        'emode': _em,\n        'eback': _eBack,\n"),
("      t('SilgiMod:$_em');\n","      t('SilgiMod:$_em');\n      t('SilgiGeri:${_eBack ? 1 : 0}');\n"),
("""            _toggle(Icons.border_color, 'Sadece fosforluyu sil', widget.eraseMode == 2, () {
              _em = widget.eraseMode == 2 ? 0 : 2;
              widget.onToolChanged?.call('SilgiMod:$_em');
              _persist();
            }),
          ],
        ),""","""            _toggle(Icons.border_color, 'Sadece fosforluyu sil', widget.eraseMode == 2, () {
              _em = widget.eraseMode == 2 ? 0 : 2;
              widget.onToolChanged?.call('SilgiMod:$_em');
              _persist();
            }),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _toggle(Icons.undo_rounded, 'Silince kaleme dön', _eBack, () {
              setState(() => _eBack = !_eBack);
              widget.onToolChanged?.call('SilgiGeri:${_eBack ? 1 : 0}');
              _persist();
            }),
            const SizedBox(width: 8),
            _toggle(Icons.layers_clear_outlined, 'Sayfayı temizle', false, () {
              widget.onToolChanged?.call('SayfaTemizle');
            }),
          ],
        ),"""),
])

apply('home_hero.dart',[
("  Future<void> _showRecentAll() async {","""  Future<bool> _confirmRemove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Geçmişten kaldır'),
        content: const Text('Dosya silinmez, yalnızca son dosyalar listesinden kalkar.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Kaldır')),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _showRecentAll() async {"""),
("""                    onSelected: (v) async {
                      await RecentStore.remove(r.path);""","""                    onSelected: (v) async {
                      if (!await _confirmRemove()) return;
                      await RecentStore.remove(r.path);"""),
("""                        onSelected: (v) async {
                          await RecentStore.remove(r.path);""","""                        onSelected: (v) async {
                          if (!await _confirmRemove()) return;
                          await RecentStore.remove(r.path);"""),
])
PYEOF
echo yama tamam
