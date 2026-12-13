#!/bin/bash
python3 - <<'PYEOF'
L='build_proj/lib/'
def rd(fn): return open(L+fn,encoding='utf-8').read()
def wr(fn,s): open(L+fn,'w',encoding='utf-8').write(s)
def slice_rep(s,a_anchor,b_anchor,new,tag):
    a=s.find(a_anchor)
    if a<0 or s.count(a_anchor)!=1: print('BULUNAMADI',tag,'a',s.count(a_anchor)); return None
    b=s.find(b_anchor,a)
    if b<0: print('BULUNAMADI',tag,'b'); return None
    return s[:a]+new+s[b:]
def one(s,old,new,tag):
    if s.count(old)!=1: print('BULUNAMADI',tag,s.count(old)); return None
    return s.replace(old,new,1)

# ================= big_viewer.dart =================
s=rd('big_viewer.dart')
ok=True

READBAR=r'''  Widget _readBar(BuildContext context) {
    final accent = AppTheme.accent(context);
    final mut = AppTheme.sub(context);
    Widget item(IconData ic, String label, VoidCallback tap, {bool on = false}) => Expanded(
          child: InkWell(
            onTap: tap,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(ic, size: 22, color: on ? accent : mut),
                const SizedBox(height: 5),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: on ? accent : mut)),
              ],
            ),
          ),
        );
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.bg(context),
        border: Border(top: BorderSide(color: AppTheme.line(context))),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(
            children: [
              item(Icons.bookmark_border_rounded, 'İçindekiler', () => _menu('marks')),
              item(Icons.chat_bubble_outline_rounded, 'Notlar', () => _menu('notes')),
              item(Icons.edit_outlined, 'Kalem', () => _setTool(_Tool.pen), on: true),
              item(Icons.search, 'Ara', _openSearch),
              item(Icons.grid_view_rounded, 'Sayfalar', () => setState(() => _showStrip = !_showStrip), on: _showStrip),
            ],
          ),
        ),
      ),
    );
  }

'''
n=slice_rep(s,'  Widget _readBar(BuildContext context) {','  Widget _thumbStrip() {',READBAR,'readbar')
if n is None: ok=False
else: s=n

DOCMENU=r'''  void _docMenu() {
    final all = <String, (String, IconData, String, VoidCallback)>{
      for (final a in _penActs()) a.$1: a,
    };
    const groups = <(String, List<String>, IconData)>[
      ('Belgede gezin', ['search', 'jump', 'marks', 'notes'], Icons.menu_book_outlined),
      ('Sayfaları düzenle', ['studio', 'addpage', 'crop', 'rotate', 'split', 'delete'], Icons.dashboard_outlined),
      ('Dışa aktar ve paylaş', ['share', 'saveas', 'print', 'word', 'toimg', 'compress'], Icons.ios_share_rounded),
      ('Gelişmiş', ['form', 'imgplace', 'fixtext', 'redact', 'editink', 'flatten', 'watermark', 'exttext', 'pdfinfo'], Icons.tune_rounded),
      ('Görünüm ve tercihler', ['zoomwin', 'stylusonly'], Icons.visibility_outlined),
    ];
    const swatch = [Color(0xFF3864EF), Color(0xFF8952D8), Color(0xFFDF414E), Color(0xFF009E87), Color(0xFFD17C0C)];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        Widget row(String k, Color sw) {
          final a = all[k]!;
          final danger = k == 'delete';
          final c = danger ? const Color(0xFFE44A59) : sw;
          return Column(
            children: [
              Divider(height: 1, color: AppTheme.line(ctx)),
              InkWell(
                onTap: () {
                  Navigator.pop(ctx);
                  a.$4();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      Icon(a.$2, color: c, size: 21),
                      const SizedBox(width: 14),
                      Expanded(child: Text(a.$3, style: TextStyle(fontSize: 13.5, color: danger ? c : AppTheme.text(ctx)))),
                    ],
                  ),
                ),
              ),
            ],
          );
        }

        final kids = <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 6, 0, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppTheme.text(ctx))),
                ),
                InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => Navigator.pop(ctx),
                  child: Container(
                    width: 29,
                    height: 29,
                    decoration: BoxDecoration(color: AppTheme.fill(ctx), shape: BoxShape.circle),
                    child: Icon(Icons.close_rounded, size: 17, color: AppTheme.text(ctx)),
                  ),
                ),
              ],
            ),
          ),
        ];
        var n = 0;
        for (final g in groups) {
          final ks = g.$2.where((k) => all[k] != null).toList();
          if (ks.isEmpty) continue;
          final sw = swatch[n % swatch.length];
          kids.add(
            Container(
              margin: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                border: Border.all(color: AppTheme.line(ctx)),
                borderRadius: BorderRadius.circular(15),
              ),
              clipBehavior: Clip.antiAlias,
              child: Theme(
                data: Theme.of(ctx).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  initiallyExpanded: n == 0,
                  shape: const Border(),
                  collapsedShape: const Border(),
                  tilePadding: const EdgeInsets.symmetric(horizontal: 13),
                  childrenPadding: const EdgeInsets.fromLTRB(15, 0, 15, 6),
                  leading: Icon(g.$3, color: sw, size: 21),
                  title: Text(g.$1, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: AppTheme.text(ctx))),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(color: AppTheme.fill(ctx), borderRadius: BorderRadius.circular(10)),
                        child: Text('${ks.length}', style: TextStyle(fontSize: 11, color: AppTheme.sub(ctx))),
                      ),
                      const SizedBox(width: 6),
                      Icon(Icons.expand_more_rounded, size: 20, color: AppTheme.sub(ctx)),
                    ],
                  ),
                  children: [for (final k in ks) row(k, sw)],
                ),
              ),
            ),
          );
          n++;
        }
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 19),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: kids,
            ),
          ),
        );
      },
    );
  }

'''
n=slice_rep(s,'  void _docMenu() {','  Widget _header(BuildContext context) {',DOCMENU,'docmenu')
if n is None: ok=False
else: s=n

HEADER=r'''  Widget _pageSub(BuildContext context) {
    final st = TextStyle(fontSize: 11, color: AppTheme.sub(context), fontFeatures: const [FontFeature.tabularFigures()]);
    return ValueListenableBuilder<int>(
      valueListenable: _page,
      builder: (context, page, _) => ValueListenableBuilder<int>(
        valueListenable: _total,
        builder: (context, total, _) => Text(total > 0 ? 'Sayfa $page / $total' : 'Sayfa $page', style: st),
      ),
    );
  }

  Widget _pill(String t, bool solid, VoidCallback tap) {
    final accent = AppTheme.accent(context);
    return GestureDetector(
      onTap: tap,
      child: Container(
        height: 33,
        padding: const EdgeInsets.symmetric(horizontal: 13),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: solid ? accent : AppTheme.fill(context), borderRadius: BorderRadius.circular(11)),
        child: Text(t, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: solid ? AppTheme.onAccent(context) : accent)),
      ),
    );
  }

  Widget _editBar(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(2, top + 5, 8, 5),
      decoration: BoxDecoration(
        color: AppTheme.bg(context),
        border: Border(bottom: BorderSide(color: AppTheme.line(context))),
      ),
      child: Row(
        children: [
          IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.chevron_left_rounded, size: 30), onPressed: () => Navigator.maybePop(context)),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.text(context))),
                _pageSub(context),
              ],
            ),
          ),
          IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.undo_rounded, size: 21), onPressed: _hist.isEmpty ? null : _undo),
          IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.redo_rounded, size: 21), onPressed: _redo.isEmpty ? null : _redoAct),
          const SizedBox(width: 2),
          _pill(_dirty ? 'Kaydet' : 'Bitti', false, () {
            if (_dirty) {
              _saveInk();
            } else {
              _setTool(_Tool.off);
            }
          }),
          IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.more_vert_rounded, size: 22), onPressed: _docMenu),
        ],
      ),
    );
  }

  Widget _header(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(2, top + 5, 8, 5),
      decoration: BoxDecoration(
        color: AppTheme.bg(context),
        border: Border(bottom: BorderSide(color: AppTheme.line(context))),
      ),
      child: Row(
        children: [
          IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.chevron_left_rounded, size: 30), onPressed: () => Navigator.maybePop(context)),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.text(context))),
                _pageSub(context),
              ],
            ),
          ),
          ValueListenableBuilder<List<OpenDoc>>(
            valueListenable: OpenDocs.list,
            builder: (_, docs, __) => IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Açık belgeler',
              icon: Badge(
                isLabelVisible: docs.length > 1,
                label: Text('${docs.length}'),
                child: const Icon(Icons.layers_outlined, size: 22),
              ),
              onPressed: _openDocs,
            ),
          ),
          _pill('Düzenle', true, () => _setTool(_Tool.pen)),
          IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.more_vert_rounded, size: 22), onPressed: _docMenu),
        ],
      ),
    );
  }

'''
n=slice_rep(s,'  Widget _header(BuildContext context) {','  Widget _toolBtn(',HEADER,'header')
if n is None: ok=False
else: s=n

old='''      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          PdfPenToolbar('''
new='''      child: Padding(
        padding: EdgeInsets.zero,
        child: Padding(
          padding: EdgeInsets.zero,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
          _editBar(context),
          PdfPenToolbar('''
n=one(s,old,new,'pentop')
if n is None: ok=False
else: s=n
n=one(s,"bottom: (_tool == _Tool.off && !_searchOpen) ? 56.0 +","bottom: (_tool == _Tool.off && !_searchOpen) ? 62.0 +",'bottom')
if n is None: ok=False
else: s=n
if ok:
    wr('big_viewer.dart',s); print('big_viewer uygulandi')
else: print('big_viewer ATLANDI')

# ================= pdf_pen_toolbar.dart =================
p=rd('pdf_pen_toolbar.dart')
ok=True
TOOLBAR=r'''  Widget _dockTab(IconData? icon, String label, {String? call, bool panel = false, bool? active}) {
    final on = active ?? widget.activeName == label;
    final accent = AppTheme.accent(context);
    final c = on ? accent : AppTheme.sub(context);
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (panel && on) {
            setState(() => settingsOpen = !settingsOpen);
          } else {
            widget.onToolChanged?.call(call ?? label);
            if (settingsOpen) setState(() => settingsOpen = false);
          }
        },
        child: Container(
          height: 54,
          decoration: BoxDecoration(
            color: on ? Color.alphaBlend(accent.withValues(alpha: 0.10), AppTheme.bg(context)) : Colors.transparent,
            border: on ? Border(bottom: BorderSide(color: accent, width: 2)) : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              icon == null ? CustomPaint(size: const Size(22, 22), painter: _Dashed(c)) : Icon(icon, size: 22, color: c),
              const SizedBox(height: 3),
              Text(label, maxLines: 1, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: c)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _qDot(Color c, bool picked, VoidCallback tap) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: tap,
      child: Container(
        width: 31,
        height: 30,
        alignment: Alignment.center,
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(shape: BoxShape.circle, border: picked ? Border.all(color: AppTheme.accent(context), width: 1.6) : null),
          child: Container(
            width: 17,
            height: 17,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: AppTheme.line(context))),
          ),
        ),
      ),
    );
  }

  Widget _qSep() => Container(width: 1, height: 19, margin: const EdgeInsets.symmetric(horizontal: 7), color: AppTheme.line(context));

  Widget _quickBar() {
    final accent = AppTheme.accent(context);
    final tool = widget.activeName;
    final colorTool = tool == 'Kalem' || tool == 'Fosforlu';
    final left = <Widget>[];
    if (colorTool) {
      final pal = _pal;
      for (var i = 0; i < pal.length && i < 5; i++) {
        left.add(_qDot(pal[i], selectedColor == i, () => _pickColor(pal[i], index: i)));
      }
      left.add(_qSep());
      for (var i = 0; i < _presets.length; i++) {
        final w = _presets[i];
        final sel = (strokeWidth - w).abs() < 0.01;
        left.add(GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _setWidth(w),
          child: Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: sel ? AppTheme.accentSoft(context) : Colors.transparent, borderRadius: BorderRadius.circular(8)),
            child: Container(
              width: 4.0 + i * 4,
              height: 4.0 + i * 4,
              decoration: BoxDecoration(color: sel ? accent : AppTheme.text2(context), shape: BoxShape.circle),
            ),
          ),
        ));
      }
    } else if (tool == 'Silgi') {
      left.add(TextButton(
        onPressed: () {
          _em = widget.eraseMode == 0 ? 1 : 0;
          widget.onToolChanged?.call('SilgiMod:$_em');
          _persist();
        },
        child: Text(widget.eraseMode == 0 ? 'Çizginin tamamı' : 'Bölgesel silgi', style: const TextStyle(fontSize: 12)),
      ));
    } else {
      left.add(Text(tool == 'Seçim' ? 'Çizimin çevresini işaretle' : (tool == 'Metin' ? 'Sayfaya dokunarak yerleştir' : 'Şekil çiz'), style: TextStyle(fontSize: 12, color: AppTheme.sub(context))));
    }
    for (final e in widget.extras) {
      left.add(GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: e.onTap,
        child: SizedBox(width: 34, height: 30, child: Icon(e.icon, size: 20, color: AppTheme.text(context))),
      ));
    }
    return Container(
      height: 43,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      color: AppTheme.bg(context),
      child: Row(
        children: [
          Expanded(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: left))),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() {
              collapsed = true;
              settingsOpen = false;
            }),
            child: SizedBox(width: 34, height: 30, child: Icon(Icons.unfold_less_rounded, size: 20, color: AppTheme.sub(context))),
          ),
          if (tool == 'Kalem' || tool == 'Fosforlu' || tool == 'Silgi')
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => settingsOpen = !settingsOpen),
              child: SizedBox(width: 34, height: 30, child: Icon(Icons.tune_rounded, size: 20, color: settingsOpen ? accent : AppTheme.text(context))),
            ),
        ],
      ),
    );
  }

  Widget _toolbar() {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.bg(context),
        border: Border(bottom: BorderSide(color: AppTheme.line(context))),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                _dockTab(penIcons[selectedPen], 'Kalem', call: penNames[selectedPen], panel: true),
                _dockTab(Icons.border_color, 'Fosforlu', panel: true),
                _dockTab(Icons.auto_fix_normal_rounded, 'Silgi', panel: true),
                _dockTab(Icons.category_outlined, 'Şekiller'),
                _dockTab(null, 'Seçim'),
                _dockTab(Icons.text_fields_rounded, 'Metin'),
                _dockTab(Icons.more_horiz_rounded, 'Diğer', active: false),
              ],
            ),
          ),
          Divider(height: 1, color: AppTheme.line(context)),
          _quickBar(),
        ],
      ),
    );
  }

'''
n=slice_rep(p,'  Widget _toolbar() {','  Widget _plain(double w, IconData icon',TOOLBAR,'toolbar')
if n is None: ok=False
else: p=n
n=one(p,'''            const SizedBox(height: 10),
            _settingsPanel(),''','''            const SizedBox(height: 8),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 9), child: _settingsPanel()),''','panelpad')
if n is None: ok=False
else: p=n
n=one(p,"      child: _k == 'er' ? _eraserPanel() : _penPanelBody(),",'''      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(_k == 'er' ? 'Silgi' : (_k == 'hl' ? 'Fosforlu kalem' : 'Kalem'), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppTheme.text(context))),
              ),
              InkWell(
                customBorder: const CircleBorder(),
                onTap: () => setState(() => settingsOpen = false),
                child: Container(
                  width: 27,
                  height: 27,
                  decoration: BoxDecoration(color: AppTheme.fill(context), shape: BoxShape.circle),
                  child: Icon(Icons.close_rounded, size: 16, color: AppTheme.text2(context)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _k == 'er' ? _eraserPanel() : _penPanelBody(),
        ],
      ),''','panelhead')
if n is None: ok=False
else: p=n
n=one(p,'''        _label('Kalınlık'),
        Row(
          children: [
            for (final p in _presets) _presetLine(p),''','''        Container(
          height: 49,
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(color: AppTheme.fill(context), borderRadius: BorderRadius.circular(10)),
          child: CustomPaint(
            size: const Size(double.infinity, 49),
            painter: _Wave(strokeWidth, _cur.withValues(alpha: opacity)),
          ),
        ),
        _label('Kalınlık'),
        Row(
          children: [
            for (final p in _presets) _presetLine(p),''','preview')
if n is None: ok=False
else: p=n
if ok:
    wr('pdf_pen_toolbar.dart',p); print('kalem cubugu uygulandi')
else: print('kalem cubugu ATLANDI')
PYEOF
echo yama tamam
