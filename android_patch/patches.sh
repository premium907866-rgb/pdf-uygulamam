#!/bin/bash
# Dis tasarim + okuyucu cubugu (5 yama birlestirildi)
# Okuyucu: 5 araclik cubuk (Kalem, Fosforlu, Silgi, Secim, Daha fazla), Ayrintilar acilir bolumu, sabit Bitti.
python3 - <<'PYEOF'
f='build_proj/lib/pdf_pen_toolbar.dart'
try:
    s=open(f,encoding='utf-8').read()
except Exception:
    print('BULUNAMADI pen toolbar dosyasi yok'); raise SystemExit
o=s
ok=True
def rep(a,b):
    global s,ok
    if s.count(a)!=1:
        print('BULUNAMADI',a[:70].replace('\n','|')); ok=False; return
    s=s.replace(a,b)

rep("  bool _bottom = false;\n","  bool _bottom = false;\n  bool _adv = false;\n")

rep("            widget.onToolChanged?.call(call ?? label);\n",
"            if (call == 'DahaFazla') {\n              _moreSheet();\n            } else {\n              widget.onToolChanged?.call(call ?? label);\n            }\n")

rep("""                  if (!_hide.contains('Şekiller')) _dockTab(Icons.category_outlined, 'Şekiller'),
                  if (!_hide.contains('Seçim')) _dockTab(null, 'Seçim'),
                  if (!_hide.contains('Metin')) _dockTab(Icons.text_fields_rounded, 'Metin'),
                  _dockTab(Icons.more_horiz_rounded, 'Diğer', active: false),
""","""                  if (!_hide.contains('Seçim')) _dockTab(null, 'Seçim'),
                  _dockTab(Icons.apps_rounded, 'Daha fazla', call: 'DahaFazla', active: widget.activeName == 'Metin' || widget.activeName == 'Şekiller'),
""")

rep("    const names = ['Fosforlu', 'Silgi', 'Şekiller', 'Seçim', 'Metin'];\n","    const names = ['Fosforlu', 'Silgi', 'Seçim'];\n")

# El simgesi: dokununca "Sadece kalem" acilir; parmak kaydirir, sadece kalem cizer.
rep("          Expanded(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: left))),\n",
"""          Expanded(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: left))),
          if (tool == 'Kalem' || tool == 'Fosforlu')
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                final nv = !widget.stylusOnly;
                _sty = nv;
                widget.onToolChanged?.call('SadeceKalem:${nv ? 1 : 0}');
                _persist();
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(nv ? 'Parmakla kaydır, kalemle çiz.' : 'Parmak da çizer.'), duration: const Duration(seconds: 1)));
              },
              child: SizedBox(width: 34, height: 30, child: Icon(Icons.pan_tool_alt_outlined, size: 20, color: widget.stylusOnly ? accent : AppTheme.text(context))),
            ),
""")

rep("  void _editDock() {\n","""  void _moreSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        Widget tile(IconData ic, String label, String ev) => Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  Navigator.pop(ctx);
                  widget.onToolChanged?.call(ev);
                },
                child: Container(
                  height: 84,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(color: AppTheme.fill(ctx), borderRadius: BorderRadius.circular(16)),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(ic, size: 26, color: AppTheme.accent(ctx)),
                      const SizedBox(height: 6),
                      Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.text(ctx))),
                    ],
                  ),
                ),
              ),
            );
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Daha fazla', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppTheme.text(ctx))),
                const SizedBox(height: 12),
                Row(
                  children: [
                    tile(Icons.text_fields_rounded, 'Yazı', 'Metin'),
                    tile(Icons.category_outlined, 'Şekil', 'Şekiller'),
                    tile(Icons.image_outlined, 'Görsel', 'Resim'),
                    tile(Icons.sticky_note_2_outlined, 'Yapışkan', 'Yapışkan'),
                  ],
                ),
                const SizedBox(height: 6),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.tune_rounded, color: AppTheme.accent(ctx)),
                  title: const Text('Tüm işaretleme araçları'),
                  onTap: () {
                    Navigator.pop(ctx);
                    widget.onToolChanged?.call('Diğer');
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _editDock() {
""")

rep("          _k == 'er' ? _eraserPanel() : _penPanelBody(),\n","""          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.5),
            child: SingleChildScrollView(child: _k == 'er' ? _eraserPanel() : _penPanelBody()),
          ),
          const SizedBox(height: 10),
          _bittiBtn(),
""")

rep("        _optRow(isPen),\n        _label('Kalınlık'),\n","        _label('Kalınlık'),\n")

rep("        if (isPen)\n          Row(\n            children: [\n              _toggle(Icons.touch_app_outlined, 'Basınç duyarlılığı', pressure, () {",
"        _advToggle(),\n        if (_adv) ...[\n        _optRow(isPen),\n        if (isPen)\n          Row(\n            children: [\n              _toggle(Icons.touch_app_outlined, 'Basınç duyarlılığı', pressure, () {")

rep("          ),\n        ],\n      ],\n    );\n  }\n\n  Widget _optRow(bool isPen) {\n","""          ),
        ],
        const SizedBox(height: 10),
        _barRow(),
        ],
      ],
    );
  }

  Widget _advToggle() {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() => _adv = !_adv),
      child: Container(
        height: 44,
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: AppTheme.fill(context), borderRadius: BorderRadius.circular(14)),
        child: Row(
          children: [
            Expanded(child: Text('Ayrıntılar', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.text(context)))),
            Icon(_adv ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: AppTheme.sub(context)),
          ],
        ),
      ),
    );
  }

  Widget _bittiBtn() {
    return SizedBox(
      width: double.infinity,
      height: 46,
      child: FilledButton(
        style: FilledButton.styleFrom(backgroundColor: AppTheme.accent(context), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
        onPressed: () => setState(() => settingsOpen = false),
        child: const Text('Bitti', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
      ),
    );
  }

  Widget _optRow(bool isPen) {
""")

if ok and s!=o:
    open(f,'w',encoding='utf-8').write(s); print('pen toolbar OK')
else:
    print('pen toolbar DEGISMEDI')

g='build_proj/lib/big_viewer.dart'
try:
    t=open(g,encoding='utf-8').read()
    a="      case 'Resim':\n        _menu('imgplace');\n        break;\n"
    if t.count(a)==1:
        t=t.replace(a,a+"      case 'Yapışkan':\n        _penPostIt();\n        break;\n")
        open(g,'w',encoding='utf-8').write(t); print('big_viewer OK')
    else:
        print('BULUNAMADI big_viewer Resim case')
except Exception:
    print('BULUNAMADI big_viewer dosyasi yok')
PYEOF

# Dis tasarim 1: alt cubuk (buyuk Yeni dugmesi) + Ana Sayfa sadelesme.
python3 - <<'PYEOF'
def patch(path, edits, label):
    try:
        s=open(path,encoding='utf-8').read()
    except Exception:
        print('BULUNAMADI dosya yok',path); return
    o=s; ok=True
    for a,b in edits:
        if s.count(a)!=1:
            print('BULUNAMADI',label,a[:70].replace('\n','|')); ok=False; continue
        s=s.replace(a,b)
    if ok and s!=o:
        open(path,'w',encoding='utf-8').write(s); print(label,'OK')
    else:
        print(label,'DEGISMEDI')

# ---- app_main.dart: buyuk yuvarlak Yeni dugmesi ----
old_add = """  Widget _addNav() {
    return Expanded(
      child: Center(
        child: Transform.translate(
          offset: const Offset(0, -6),
          child: GestureDetector(
            onTap: _create,
            onLongPress: _createImport,
            child: Container(
              width: 46,
              height: 38,
              decoration: BoxDecoration(
                color: AppTheme.blue,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [BoxShadow(color: AppTheme.blue.withValues(alpha: 0.30), blurRadius: 10, offset: const Offset(0, 4))],
              ),
              child: const Icon(Icons.add_rounded, color: Colors.white, size: 26),
            ),
          ),
        ),
      ),
    );
  }
"""
new_add = """  Widget _addNav() {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _create,
        onLongPress: _createImport,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Transform.translate(
              offset: const Offset(0, -10),
              child: Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: AppTheme.blue,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: AppTheme.blue.withValues(alpha: 0.38), blurRadius: 14, offset: const Offset(0, 5))],
                ),
                child: const Icon(Icons.add_rounded, color: Colors.white, size: 32),
              ),
            ),
            Transform.translate(
              offset: const Offset(0, -10),
              child: Text('Yeni', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppTheme.accent(context))),
            ),
          ],
        ),
      ),
    );
  }
"""
patch('build_proj/lib/app_main.dart',[
 (old_add,new_add),
 ("          height: 66,\n          child: Row(","          height: 72,\n          child: Row("),
],'app_main')

# ---- home_hero.dart: sade Ana Sayfa ----
patch('build_proj/lib/home_hero.dart',[
 ("const List<String> _quickDefault = ['newfolder', 'newnb', 'upload', 'scan', 'note'];","const List<String> _quickDefault = ['newnb', 'upload', 'scan', 'note'];"),
 ("if (s != null && s.length == 5 && mounted)","if (s != null && s.length == 4 && mounted)"),
 ("""        padding: const EdgeInsets.fromLTRB(0, 4, 0, 0),
        decoration: const BoxDecoration(),
""","""        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          color: AppTheme.card(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppTheme.line(context)),
        ),
"""),
 ("""            Row(
              children: [
                Text('Araçlar', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: txt)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('değiştirmek için basılı tut', style: TextStyle(fontSize: 11, color: AppTheme.sub(context))),
                ),
              ],
            ),
            const SizedBox(height: 14),
""",""),
 ("""      if (recents.isNotEmpty) ...[
        _heading('Kaldığın yerden', action: 'Tümü', onAction: _showRecentAll),
        const SizedBox(height: 10),
        SizedBox(
          height: 200,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: recents.length > 4 ? 4 : recents.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) => _recentCard(recents[i]),
          ),
        ),
        const SizedBox(height: 22),
      ],
      _heading('Son dosyalar', action: 'Tümünü gör', onAction: _showRecentAll),
""","""      _heading('Son Açılanlar', action: 'Tümü', onAction: _showRecentAll),
"""),
 ("                  _kindBox(r.name, 41, 43),\n","                  _leadThumb(r),\n"),
 ("    return [\n      _heading('Favoriler', action: favs.isEmpty ? null : 'Tümünü gör', onAction: () {","    if (favs.isEmpty) return <Widget>[];\n    return [\n      _heading('Favoriler', action: favs.isEmpty ? null : 'Tümünü gör', onAction: () {"),
 ("              TextButton(onPressed: _customize, child: const Text('Özelleştir')),\n",""),
],'home_hero')
PYEOF

# Dis tasarim 2: Dosyalar (Adobe tarzi grup satirlari, Sec ve siralama hapi).
python3 - <<'PYEOF'
def patch(path, edits, label):
    try:
        s=open(path,encoding='utf-8').read()
    except Exception:
        print('BULUNAMADI dosya yok',path); return
    o=s; ok=True
    for a,b in edits:
        if s.count(a)!=1:
            print('BULUNAMADI',label,a[:70].replace('\n','|')); ok=False; continue
        s=s.replace(a,b)
    if ok and s!=o:
        open(path,'w',encoding='utf-8').write(s); print(label,'OK')
    else:
        print(label,'DEGISMEDI')

helpers = """  Widget _pill(String label, {IconData? icon}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(color: AppTheme.fill(context), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 16, color: AppTheme.text(context)), const SizedBox(width: 6)],
          Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.text(context))),
        ],
      ),
    );
  }

  Widget _groupRows() {
    Widget row(IconData ic, String title, int? n, bool on, VoidCallback tap) => InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: tap,
          child: Container(
            height: 58,
            margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(color: on ? AppTheme.accentSoft(context) : Colors.transparent, borderRadius: BorderRadius.circular(14)),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: on ? AppTheme.accent(context) : AppTheme.fill(context), shape: BoxShape.circle),
                  child: Icon(ic, size: 20, color: on ? Colors.white : AppTheme.text(context)),
                ),
                const SizedBox(width: 14),
                Expanded(child: Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.text(context)))),
                if (n != null) Text('$n', style: TextStyle(fontSize: 13, color: AppTheme.sub(context))),
                const SizedBox(width: 6),
                Icon(Icons.chevron_right_rounded, color: AppTheme.sub(context)),
              ],
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.line(context)),
      ),
      child: Column(
        children: [
          row(Icons.access_time_rounded, 'Son Eklenenler', _docs.length, _view == 1 && _filter == 'Tümü', () {
            setState(() {
              _view = 1;
              _filter = 'Tümü';
              _sort = 'Yeni';
              _folder = null;
            });
          }),
          row(Icons.star_outline_rounded, 'Yıldızlılar', _docs.where(_isFav).length, _filter == 'Favoriler', () {
            setState(() {
              _view = 1;
              _filter = 'Favoriler';
              _folder = null;
            });
          }),
          row(Icons.smartphone_rounded, 'Bu Cihazda', _docs.length, _view == 0 && _filter == 'Tümü', () {
            setState(() {
              _view = 0;
              _filter = 'Tümü';
              _folder = null;
            });
          }),
          row(Icons.delete_outline_rounded, 'Çöp Kutusu', null, false, () {
            Trash.open(context).then((_) => _load());
          }),
        ],
      ),
    );
  }

  Widget _sectionTitle(String t) {
"""

pills_row = """            const SizedBox(height: 10),
            Row(
              children: [
                GestureDetector(
                  onTap: () => setState(() {
                    _selMode = !_selMode;
                    if (!_selMode) _selSet.clear();
                  }),
                  child: _pill(_selMode ? 'Bitti' : 'Seç'),
                ),
                const SizedBox(width: 8),
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  tooltip: 'Sırala',
                  onSelected: (v) => setState(() => _sort = v),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'Yeni', child: Text('Son Eklenen')),
                    PopupMenuItem(value: 'Eski', child: Text('En Eski')),
                    PopupMenuItem(value: 'Ad', child: Text('Ada Göre')),
                    PopupMenuItem(value: 'Boyut', child: Text('Boyuta Göre')),
                  ],
                  child: _pill(_sort == 'Yeni' ? 'Son Eklenen' : (_sort == 'Eski' ? 'En Eski' : (_sort == 'Ad' ? 'Ada Göre' : 'Boyuta Göre')), icon: Icons.swap_vert_rounded),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _qc,
"""

patch('build_proj/lib/files_screen.dart',[
 ("  bool get _sel => _selSet.isNotEmpty;\n","  bool _selMode = false;\n  bool get _sel => _selMode || _selSet.isNotEmpty;\n"),
 ("IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _selSet.clear())),","IconButton(\n                      icon: const Icon(Icons.close_rounded),\n                      onPressed: () => setState(() {\n                        _selSet.clear();\n                        _selMode = false;\n                      }),\n                    ),"),
 ("""                IconButton(
                  tooltip: _grid ? 'Liste görünümü' : 'Izgara görünümü',
                  icon: Icon(_grid ? Icons.view_list_rounded : Icons.grid_view_rounded, color: txt, size: 24),
                  onPressed: () => setState(() => _grid = !_grid),
                ),
""",""),
 ("                    } else if (v == 'delfolder') {\n                      if (_folder != null) _deleteFolder(_folder!);\n                    } else {","                    } else if (v == 'delfolder') {\n                      if (_folder != null) _deleteFolder(_folder!);\n                    } else if (v == 'view') {\n                      setState(() => _grid = !_grid);\n                    } else {"),
 ("                    const PopupMenuItem(value: 'refresh', child: Text('Yenile')),\n                    const PopupMenuItem(value: 'trash', child: Text('Çöp Kutusu')),\n","                    PopupMenuItem(value: 'view', child: Text(_grid ? 'Liste görünümü' : 'Izgara görünümü')),\n                    const PopupMenuItem(value: 'refresh', child: Text('Yenile')),\n"),
 ("            const SizedBox(height: 10),\n            TextField(\n              controller: _qc,\n",pills_row),
 ("              _segments(),\n","              _groupRows(),\n"),
 ("  Widget _sectionTitle(String t) {\n",helpers),
 (r"(_view == 1 ? 'Tüm PDF\'ler' : 'Belgeler')","(_filter == 'Favoriler' ? 'Yıldızlılar' : (_view == 1 ? 'Son Eklenenler' : 'Belgeler'))"),
],'files_screen')
PYEOF

# Dis tasarim 3: Araclar (kategori cipleri, buyuk PDF Birlestir karti, 2 sutun).
python3 - <<'PYEOF'
path='build_proj/lib/tools_hub.dart'
try:
    s=open(path,encoding='utf-8').read()
except Exception:
    print('BULUNAMADI dosya yok'); raise SystemExit
o=s; ok=True
chips = """        if (q.isEmpty) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final e in <MapEntry<String, String>>[const MapEntry('all', 'Tümü'), for (final c in _cats) MapEntry(c.id, c.title)])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(e.value, style: TextStyle(fontWeight: FontWeight.w700, color: _sel == e.key ? Colors.white : AppTheme.text(context))),
                      selected: _sel == e.key,
                      showCheckmark: false,
                      selectedColor: AppTheme.accent(context),
                      backgroundColor: AppTheme.fill(context),
                      side: BorderSide.none,
                      shape: const StadiumBorder(),
                      onSelected: (_) => setState(() => _sel = e.key),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (q.isEmpty && _sel == 'all')
          for (final t in all.where((e) => _lc(e.label) == 'pdf birleştir').take(1))
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Material(
                color: AppTheme.card(context),
                borderRadius: BorderRadius.circular(22),
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () => _open(t),
                  child: Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: AppTheme.line(context))),
                    child: Row(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(color: AppTheme.accent(context).withValues(alpha: 0.13), borderRadius: BorderRadius.circular(18)),
                          child: Icon(t.icon, color: AppTheme.accent(context), size: 30),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(t.label, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
                              const SizedBox(height: 2),
                              Text('Birden çok PDF\\'yi tek dosyada topla', style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context))),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: AppTheme.sub(context)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
"""
edits=[
 ("  bool _searching = false;\n","  bool _searching = false;\n  String _sel = 'all';\n"),
 ("        if (q.isEmpty && _recent.isNotEmpty) ...[\n", chips+"        if (q.isEmpty && _sel == 'all' && _recent.isNotEmpty) ...[\n"),
 ("""        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 0.82,
          children: [for (final t in tools) _tile(c, t)],""","""        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.35,
          children: [for (final t in tools) _tile(c, t)],"""),
 ("            if ((byCat[c.id] ?? const []).isNotEmpty) _group(c, byCat[c.id]!),","            if ((byCat[c.id] ?? const []).isNotEmpty && (_sel == 'all' || _sel == c.id || q.isNotEmpty)) _group(c, byCat[c.id]!),"),
]
for a,b in edits:
    if s.count(a)!=1:
        print('BULUNAMADI',a[:60].replace('\n','|')); ok=False; continue
    s=s.replace(a,b)
if ok and s!=o:
    open(path,'w',encoding='utf-8').write(s); print('tools_hub OK')
else: print('tools_hub DEGISMEDI')
PYEOF

# Dis tasarim 4: Ayarlar (Gorunum / Yazma ve Kaydirma / Belgeler / Guvenlik ve Dil / Destek). Giris ve Premium yok.
python3 - <<'PYEOF'
path='build_proj/lib/settings_page.dart'
try:
    s=open(path,encoding='utf-8').read()
except Exception:
    print('BULUNAMADI dosya yok'); raise SystemExit
o=s; ok=True
edits=[
 ("""      _SRow(Icons.public_rounded, 'Dil', () => _info('Dil', 'Uygulama dili Türkçe. Başka dil seçeneği yok.'), value: 'Türkçe'),
      _SRow(Icons.swipe_vertical_rounded""","""      _SRow(Icons.swipe_vertical_rounded"""),
 ("""      _SRow(Icons.lock_outline_rounded, 'Gizlilik ve Güvenlik', () => _info('Gizlilik ve Güvenlik', 'Dosyaların cihazında saklanır ve cihazında işlenir. Uygulama hesap veya şifre istemez.')),
    ];
""","""    ];
    final sec = <_SRow>[
      _SRow(Icons.lock_outline_rounded, 'Gizlilik ve Güvenlik', () => _info('Gizlilik ve Güvenlik', 'Dosyaların cihazında saklanır ve cihazında işlenir. Uygulama hesap veya şifre istemez.')),
      _SRow(Icons.public_rounded, 'Dil', () => _info('Dil', 'Uygulama dili Türkçe. Başka dil seçeneği yok.'), value: 'Türkçe'),
    ];
"""),
 ("            _head('Tema'),","            _head('Görünüm'),"),
 ("if (q.isEmpty) _head('Tercihler') else","if (q.isEmpty) _head('Yazma ve Kaydırma') else"),
 ("""          _card(docs),
          if (q.isEmpty) _head('Destek')""","""          _card(docs),
          if (q.isEmpty) _head('Güvenlik ve Dil') else const SizedBox(height: 14),
          _card(sec),
          if (q.isEmpty) _head('Destek')"""),
]
for a,b in edits:
    if s.count(a)!=1:
        print('BULUNAMADI',a[:60].replace('\n','|')); ok=False; continue
    s=s.replace(a,b)
if ok and s!=o:
    open(path,'w',encoding='utf-8').write(s); print('settings OK')
else: print('settings DEGISMEDI')
PYEOF
