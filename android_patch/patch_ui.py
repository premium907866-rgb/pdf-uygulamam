import os
import sys

L = sys.argv[1]


def rd(n):
    return open(os.path.join(L, n), encoding='utf-8').read()


def wr(n, s):
    open(os.path.join(L, n), 'w', encoding='utf-8').write(s)


def edit(name, pairs, tag):
    try:
        s = rd(name)
    except Exception as e:
        print(tag, ': dosya yok', e)
        return False
    for a, b in pairs:
        if s.count(a) != 1:
            print(tag, ': isaret yok ->', a[:60].replace('\n', ' '))
            return False
    for a, b in pairs:
        s = s.replace(a, b, 1)
    wr(name, s)
    print(tag, ': tamam')
    return True


TB = 'pdf_pen_toolbar.dart'
EXTRA_OK = edit(TB, [
    ('class PdfPenToolbar extends StatefulWidget {',
     'class PenExtra {\n  final IconData icon;\n  final String label;\n  final VoidCallback onTap;\n  const PenExtra(this.icon, this.label, this.onTap);\n}\n\nclass PdfPenToolbar extends StatefulWidget {'),
    ('  final String activeName;\n', '  final String activeName;\n  final List<PenExtra> extras;\n'),
    ("    this.activeName = 'Kalem',\n  });", "    this.activeName = 'Kalem',\n    this.extras = const [],\n  });"),
    ("            _separator(),\n            _toolButton(Icons.more_horiz_rounded, 'Diğer'),\n",
     "            for (final e in widget.extras)\n              IconButton(\n                tooltip: e.label,\n                onPressed: e.onTap,\n                icon: Icon(e.icon, size: 25, color: const Color(0xFF25232D)),\n              ),\n            _separator(),\n            _toolButton(Icons.more_horiz_rounded, 'Diğer'),\n"),
], 'cubuk extras')

edit(TB, [
    ('math.min(372.0, MediaQuery.of(context).size.width - 28)', 'math.min(300.0, MediaQuery.of(context).size.width - 28)'),
    ('padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),', 'padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),'),
    ('              height: 62,\n', '              height: 46,\n'),
    ('Icon(penIcons[index], size: 30, color: penTints[index]),', 'Icon(penIcons[index], size: 24, color: penTints[index]),'),
    ('                  width: 36,\n                  height: 36,\n                  padding: const EdgeInsets.all(3),',
     '                  width: 28,\n                  height: 28,\n                  padding: const EdgeInsets.all(2),'),
    ('SizedBox(width: 62, height: 30, child: CustomPaint', 'SizedBox(width: 40, height: 26, child: CustomPaint'),
    ('SizedBox(width: 62, height: 30, child: Align', 'SizedBox(width: 40, height: 26, child: Align'),
    ('        width: 34,\n        height: 34,\n        decoration: const BoxDecoration(color: Color(0xFFEDEBF4), shape: BoxShape.circle),\n        child: Icon(icon, size: 20, color: _ink),',
     '        width: 28,\n        height: 28,\n        decoration: const BoxDecoration(color: Color(0xFFEDEBF4), shape: BoxShape.circle),\n        child: Icon(icon, size: 18, color: _ink),'),
], 'kucuk panel')

PINS = r"""  List<String> _pins = [];
  bool _pinsLoaded = false;

  Future<File> _pinFile() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/pen_pins.json');
  }

  Future<void> _loadPins() async {
    _pinsLoaded = true;
    try {
      final f = await _pinFile();
      if (await f.exists()) {
        final data = jsonDecode(await f.readAsString());
        if (data is List && mounted) {
          setState(() => _pins = data.whereType<String>().toList());
        }
      }
    } catch (_) {}
  }

  Future<void> _savePins() async {
    try {
      await (await _pinFile()).writeAsString(jsonEncode(_pins));
    } catch (_) {}
  }

  void _penPostIt() {
    showModalBottomSheet<void>(
      context: context,
      builder: (c2) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < kPaper.length; i++)
              ListTile(
                leading: CircleAvatar(radius: 10, backgroundColor: kPaper[i]),
                title: Text(kPaperNames[i]),
                onTap: () {
                  Navigator.pop(c2);
                  _addPostIt(i);
                },
              ),
          ],
        ),
      ),
    );
  }

  List<(String, IconData, String, VoidCallback)> _penActs() => [
        ('kaydir', _nav ? Icons.edit_outlined : Icons.pan_tool_alt_outlined, _nav ? 'Çizime dön' : 'Kaydır', _toggleNav),
        ('postit', Icons.sticky_note_2_outlined, 'Post-it Ekle', _penPostIt),
        ('postitburn', Icons.layers_outlined, 'Post-itleri sayfaya işle', () => _menu('stickyburn')),
        ('sticker', Icons.emoji_emotions_outlined, 'Çıkartma ve Damga', () => _setAux(2)),
        ('laser', Icons.touch_app_outlined, 'Lazer İşaretçi', () => _setAux(3)),
        ('underline', Icons.format_underlined, 'Alt Çizgi', () => _setTool(_Tool.line)),
        ('tape', Icons.border_color_outlined, 'Bant Fosforlu', () {
          _setTool(_Tool.hl);
          setState(() => _tape = true);
        }),
        ('erasemode', Icons.auto_fix_normal_outlined, 'Silgi Modu', () {
          setState(() => _eraseMode = _eraseMode == 0 ? 1 : 0);
          _snack(_eraseMode == 0 ? 'Silgi: dokunduğun çizgi tamamen silinir.' : 'Silgi: sadece sürttüğün yer silinir.');
          _setTool(_Tool.eraser);
        }),
        ('fixtext', Icons.spellcheck, 'Metni Düzelt', () => _setTool(_Tool.fix)),
        ('redact', Icons.visibility_off_outlined, 'Karartma', () => _setTool(_Tool.redact)),
        ('jump', Icons.looks_one_outlined, 'Sayfaya Git', () => _menu('jump')),
        ('clip', Icons.content_cut, 'Parça Kes (deftere ekle)', () => _menu('clip')),
        ('marks', Icons.bookmark_border_rounded, 'İçindekiler / Yer İmleri', () => _menu('marks')),
        ('notes', Icons.comment_outlined, 'Vurgu ve Notlar', () => _menu('notes')),
        ('editink', Icons.edit_note_rounded, 'Çizimleri Düzenle', () => _menu('editink')),
        ('form', Icons.assignment_outlined, 'Formu Doldur', () => _menu('form')),
        ('studio', Icons.dashboard_outlined, 'Sayfa Stüdyosu', () => _menu('studio')),
        ('crop', Icons.crop_rounded, 'Sayfaları Kırp', () => _menu('crop')),
        ('imgplace', Icons.add_photo_alternate_outlined, 'Resim Ekle / Değiştir', () => _menu('imgplace')),
        ('rotate', Icons.rotate_right_rounded, 'Bu Sayfayı Döndür', () => _menu('rotate')),
        ('delete', Icons.delete_outline_rounded, 'Bu Sayfayı Sil', () => _menu('delete')),
        ('compress', Icons.compress_rounded, 'Sıkıştır', () => _menu('compress')),
        ('word', Icons.description_outlined, 'Word\'e Dönüştür (.docx)', () => _menu('word')),
        ('print', Icons.print_outlined, 'Yazdır', () => _menu('print')),
        ('saveas', Icons.save_alt_rounded, 'Cihaza Farklı Kaydet', () => _menu('saveas')),
        ('share', Icons.share_outlined, 'Paylaş', () => _menu('share')),
      ];

  List<PenExtra> _pinExtras() {
    if (!_pinsLoaded) _loadPins();
    final acts = _penActs();
    final out = <PenExtra>[];
    for (final k in _pins) {
      for (final a in acts) {
        if (a.$1 == k) out.add(PenExtra(a.$2, a.$3, a.$4));
      }
    }
    return out;
  }

  void _penMore() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final acts = _penActs();
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.85),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 8, 0),
                    child: Row(
                      children: [
                        const Expanded(child: Text('Diğer', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
                        TextButton(
                          onPressed: _pins.isEmpty
                              ? null
                              : () {
                                  set(() => _pins = []);
                                  setState(() {});
                                  _savePins();
                                },
                          child: const Text('Çubuğu sıfırla'),
                        ),
                        IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
                      ],
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 0, 20, 6),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Raptiyeye basarak bir özelliği üst çubuğa taşıyabilirsin.', style: TextStyle(fontSize: 12.5, color: Colors.black54)),
                    ),
                  ),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final a in acts)
                          ListTile(
                            dense: true,
                            leading: Icon(a.$2),
                            title: Text(a.$3),
                            onTap: () {
                              Navigator.pop(ctx);
                              a.$4();
                            },
                            trailing: IconButton(
                              tooltip: _pins.contains(a.$1) ? 'Çubuktan kaldır' : 'Çubuğa ekle',
                              icon: Icon(
                                _pins.contains(a.$1) ? Icons.push_pin : Icons.push_pin_outlined,
                                color: _pins.contains(a.$1) ? const Color(0xFF7B6CF0) : null,
                              ),
                              onPressed: () {
                                set(() {
                                  if (!_pins.remove(a.$1)) _pins.add(a.$1);
                                });
                                setState(() {});
                                _savePins();
                              },
                            ),
                          ),
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.close),
                          title: const Text('Çizimi kapat'),
                          onTap: () {
                            Navigator.pop(ctx);
                            _setTool(_Tool.off);
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

"""
V = 'big_viewer.dart'
try:
    s = rd(V)
    a = s.find('  void _penMore() {')
    z = s.find('  double _penMul = 1.0;')
    ok = EXTRA_OK and s.count('  void _penMore() {') == 1 and s.count('  double _penMul = 1.0;') == 1 and 0 <= a < z and s.count('            activeName: active,\n') == 1
    if ok:
        s = s[:a] + PINS + s[z:]
        s = s.replace('            activeName: active,\n', '            activeName: active,\n            extras: _pinExtras(),\n', 1)
        wr(V, s)
        print('diger raptiye: tamam')
    else:
        print('diger raptiye: isaret yok / cubuk yamasi yok')
except Exception as e:
    print('diger raptiye: atlandi', e)

PI = 'postit.dart'
PI_OK = edit(PI, [
    ("  final void Function(PNote) onMenu;\n\n  const PostItLayer({\n    super.key,\n    required this.controller,\n    required this.page,\n    required this.pageSize,\n    required this.zoom,\n    required this.onEdit,\n    required this.onMenu,\n  });",
     "  final void Function(PNote) onMenu;\n  final int total;\n  final VoidCallback? onFix;\n\n  const PostItLayer({\n    super.key,\n    required this.controller,\n    required this.page,\n    required this.pageSize,\n    required this.zoom,\n    required this.onEdit,\n    required this.onMenu,\n    this.total = 99999,\n    this.onFix,\n  });"),
    ("                zoom: zoom,\n                onEdit: onEdit,\n                onMenu: onMenu,\n              ),",
     "                zoom: zoom,\n                onEdit: onEdit,\n                onMenu: onMenu,\n                total: total,\n                onFix: onFix,\n              ),"),
    ("  final void Function(PNote) onMenu;\n\n  const _NoteView({\n    super.key,\n    required this.c,\n    required this.n,\n    required this.pageSize,\n    required this.zoom,\n    required this.onEdit,\n    required this.onMenu,\n  });",
     "  final void Function(PNote) onMenu;\n  final int total;\n  final VoidCallback? onFix;\n\n  const _NoteView({\n    super.key,\n    required this.c,\n    required this.n,\n    required this.pageSize,\n    required this.zoom,\n    required this.onEdit,\n    required this.onMenu,\n    required this.total,\n    this.onFix,\n  });"),
    ("    _pp.remove(e.pointer);\n    if (_pp.isEmpty && _hp < 0) {\n",
     "    _pp.remove(e.pointer);\n    if (_pp.isEmpty && _hp < 0) {\n      if (!n.locked) {\n        final pw = widget.pageSize.width;\n        final ph = widget.pageSize.height;\n        final cy = n.fy + n.s * pw / ph / 2;\n        if (cy > 1.0 && n.page < widget.total) {\n          n.page += 1;\n          n.fy = 0.04;\n          widget.c.changed();\n        } else if (cy < 0.0 && n.page > 1) {\n          n.page -= 1;\n          n.fy = 0.96 - n.s * pw / ph;\n          widget.c.changed();\n        }\n      }\n"),
    ("                if (n.locked)\n                  Positioned(\n                    top: side * 0.02,\n                    right: side * 0.04,\n                    child: Icon(Icons.lock, size: side * 0.09, color: Colors.black45),\n                  ),\n",
     "                if (n.locked)\n                  Positioned(\n                    top: side * 0.02,\n                    right: side * 0.04,\n                    child: Icon(Icons.lock, size: side * 0.09, color: Colors.black45),\n                  ),\n                if (!n.locked)\n                  Positioned(\n                    top: side * 0.02,\n                    right: side * 0.02,\n                    child: GestureDetector(\n                      behavior: HitTestBehavior.opaque,\n                      onTap: () {\n                        HapticFeedback.mediumImpact();\n                        n.locked = true;\n                        widget.c.changed();\n                        widget.onFix?.call();\n                      },\n                      child: Container(\n                        width: hs * 1.15,\n                        height: hs * 1.15,\n                        decoration: const BoxDecoration(color: Color(0xFF2E7D32), shape: BoxShape.circle),\n                        child: Icon(Icons.check_rounded, size: hs * 0.8, color: Colors.white),\n                      ),\n                    ),\n                  ),\n"),
], 'postit')

if PI_OK:
    edit(V, [
        ("          onEdit: (n) {},\n          onMenu: (n) => PostItUi.menu(context, _postits, n),",
         "          total: _total.value,\n          onFix: () {\n            if (_nav) setState(() => _nav = false);\n          },\n          onEdit: (n) => PostItUi.edit(context, _postits, n),\n          onMenu: (n) => PostItUi.menu(context, _postits, n),"),
        ("    _snack('Post-it eklendi. Fırçayla üzerine yaz; taşımak için “Kaydır” moduna geç.');",
         "    setState(() => _nav = true);\n    _cancelLive();\n    _snack('Post-it eklendi: parmağınla sürükle, yerleşince yeşil ✓ düğmesine bas.');"),
    ], 'postit goruntuleyici')

HIST = r"""  Future<void> _showRecentAll() async {
    var list = List<RecentEntry>.of(_recent);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          Future<void> refresh() async {
            await _loadRecent();
            set(() => list = List<RecentEntry>.of(_recent));
          }

          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.92,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 6, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('Geçmiş (${list.length})', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                      ),
                      if (list.isNotEmpty)
                        TextButton.icon(
                          onPressed: () async {
                            final ok = await showDialog<bool>(
                              context: ctx,
                              builder: (d) => AlertDialog(
                                title: const Text('Geçmişi temizle'),
                                content: const Text('Tüm geçmiş kayıtları kaldırılsın mı?'),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('İptal')),
                                  FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Temizle')),
                                ],
                              ),
                            );
                            if (ok == true) {
                              await RecentStore.clearAll();
                              await refresh();
                            }
                          },
                          icon: const Icon(Icons.delete_sweep_rounded),
                          label: const Text('Tümünü temizle'),
                        ),
                      IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
                    ],
                  ),
                ),
                Expanded(
                  child: list.isEmpty
                      ? const Center(child: Text('Geçmiş boş.'))
                      : ListView.builder(
                          itemCount: list.length,
                          itemBuilder: (_, i) {
                            final r = list[i];
                            return ListTile(
                              leading: PdfThumb(File(r.path), width: 40, height: 54, radius: 8),
                              title: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text(_recentDetails(r)),
                              trailing: IconButton(
                                tooltip: 'Geçmişten kaldır',
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () async {
                                  await RecentStore.remove(r.path);
                                  await refresh();
                                },
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                _openFile(File(r.path), r.name);
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

"""
try:
    s = rd('home_hero.dart')
    a = s.find('  Future<void> _showRecentAll() async {')
    z = s.find('  Future<void> _moreHome(String v) async {')
    if s.count('  Future<void> _showRecentAll() async {') == 1 and 0 <= a < z:
        wr('home_hero.dart', s[:a] + HIST + s[z:])
        print('gecmis: tamam')
    else:
        print('gecmis: isaret yok')
except Exception as e:
    print('gecmis: atlandi', e)
