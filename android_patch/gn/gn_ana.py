import sys
# kullanim: gn_ana.py files_screen.dart viewer_extras.dart out_files out_vx
def load(p):
    s = open(p, encoding='utf-8').read()
    cut = s.rfind('successfully downloaded')
    if cut > 0:
        s = s[:cut].rstrip() + '\n'
    return s

ok = True


def mk(s):
    box = {'s': s}

    def rep(a, b, n=1):
        global ok
        c = box['s'].count(a)
        if c != n:
            print('BULUNAMADI', c, a[:70].replace('\n', ' '))
            ok = False
            return
        box['s'] = box['s'].replace(a, b)
    return box, rep


fb, rep = mk(load(sys.argv[1]))

# --- yardimcilar (ust duzey)
rep("bool _isNb(String name) =>", """String _extOf(String n) {
  final i = n.lastIndexOf('.');
  return i < 0 ? '' : n.substring(i + 1).toLowerCase();
}

class _DragItem {
  final _Doc? doc;
  final String? folder;
  _DragItem({this.doc, this.folder});
}

bool _isNb(String name) =>""")

# --- FolderRow: simge
rep("  final Color? color;\n\n  const FolderRow({super.key, required this.name, required this.count, this.onTap, this.onMenu, this.color});",
    "  final Color? color;\n  final IconData? icon;\n\n  const FolderRow({super.key, required this.name, required this.count, this.onTap, this.onMenu, this.color, this.icon});")
rep("child: Icon(Icons.folder_rounded, color: widget.color ?? AppTheme.accent(context), size: 28),",
    "child: Icon(widget.icon ?? Icons.folder_rounded, color: widget.color ?? AppTheme.accent(context), size: 28),")
rep("      onLongPress: () => _mk.currentState?.showButtonMenu(),\n", "")
rep("                PopupMenuItem(value: 'color', child: Text('Renk')),\n",
    "                PopupMenuItem(value: 'color', child: Text('Renk')),\n                PopupMenuItem(value: 'icon', child: Text('Simge')),\n")

# --- durum
rep("  Map<String, int> _fcol = {};\n",
    "  Map<String, int> _fcol = {};\n  Map<String, int> _ficon = {};\n  int _only = 0;\n")
rep("    _loadColors();\n    _load();", "    _loadColors();\n    _loadIcons();\n    _load();")

# --- simge saklama + secici + klasor tasima + surukle yardimcilari
rep("  Future<void> _pickFolderColor(String f) async {", """  static const List<IconData> _fIcons = [
    Icons.folder_rounded,
    Icons.work_rounded,
    Icons.school_rounded,
    Icons.home_rounded,
    Icons.favorite_rounded,
    Icons.star_rounded,
    Icons.receipt_long_rounded,
    Icons.photo_rounded,
    Icons.music_note_rounded,
    Icons.flight_rounded,
    Icons.shopping_cart_rounded,
    Icons.lock_rounded,
  ];

  IconData? _iconOf(String f) {
    final i = _ficon[f];
    return (i != null && i >= 0 && i < _fIcons.length) ? _fIcons[i] : null;
  }

  Future<File> _icoFile() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/folder_icons.json');
  }

  Future<void> _loadIcons() async {
    try {
      final f = await _icoFile();
      if (!await f.exists()) return;
      final m = jsonDecode(await f.readAsString());
      if (m is Map && mounted) {
        setState(() => _ficon = {for (final e in m.entries) if (e.value is num) e.key.toString(): (e.value as num).toInt()});
      }
    } catch (_) {}
  }

  Future<void> _saveIcons() async {
    try {
      await (await _icoFile()).writeAsString(jsonEncode(_ficon));
    } catch (_) {}
  }

  Future<void> _pickFolderIcon(String f) async {
    final r = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Klasör simgesi'),
        content: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (var i = 0; i < _fIcons.length; i++)
              GestureDetector(
                onTap: () => Navigator.pop(ctx, i),
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: (_ficon[f] ?? 0) == i ? AppTheme.accentSoft(ctx) : AppTheme.fill(ctx),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: (_ficon[f] ?? 0) == i ? AppTheme.accent(ctx) : Colors.transparent),
                  ),
                  child: Icon(_fIcons[i], color: AppTheme.text(ctx)),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, -1), child: const Text('Varsayılan')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
        ],
      ),
    );
    if (r == null) return;
    setState(() {
      if (r <= 0) {
        _ficon.remove(f);
      } else {
        _ficon[f] = r;
      }
    });
    await _saveIcons();
  }

  Future<void> _moveFolder(String f, String to) async {
    if (_root == null) return;
    if (to == f || to.startsWith('$f/') || _parentOf(f) == to) return;
    final newRel = to.isEmpty ? _lastOf(f) : '$to/${_lastOf(f)}';
    final oldDir = '${_root!.path}/$f';
    final newDir = '${_root!.path}/$newRel';
    if (await Directory(newDir).exists()) {
      if (mounted) _snack('Orada aynı adlı bir klasör var.');
      return;
    }
    final docs = _docs.where((x) => _inFolder(x, f)).toList();
    await Directory(oldDir).rename(newDir);
    String mv(String k) => k == f ? newRel : '$newRel${k.substring(f.length)}';
    final ck = _fcol.keys.where((k) => k == f || k.startsWith('$f/')).toList();
    for (final k in ck) {
      final v = _fcol.remove(k)!;
      _fcol[mv(k)] = v;
    }
    if (ck.isNotEmpty) await _saveColors();
    final ik = _ficon.keys.where((k) => k == f || k.startsWith('$f/')).toList();
    for (final k in ik) {
      final v = _ficon.remove(k)!;
      _ficon[mv(k)] = v;
    }
    if (ik.isNotEmpty) await _saveIcons();
    for (final d in docs) {
      await _moveMeta(d.file.path, d.file.path.replaceFirst(oldDir, newDir));
    }
    if (_folder != null && (_folder == f || _folder!.startsWith('$f/'))) _folder = null;
  }

  Future<void> _dropOn(_DragItem it, String target) async {
    try {
      if (it.doc != null) {
        if (it.doc!.folder == target) return;
        await _moveFile(it.doc!.file, target);
        if (mounted) _snack('Taşındı.');
      } else if (it.folder != null) {
        await _moveFolder(it.folder!, target);
      }
    } catch (e) {
      if (mounted) _snack('Taşınamadı: $e');
    }
    await _load();
  }

  bool _canDrop(_DragItem it, String f) {
    if (it.doc != null) return it.doc!.folder != f;
    final x = it.folder!;
    return x != f && !f.startsWith('$x/') && _parentOf(x) != f;
  }

  Widget _dragFeedback(String name, IconData ic) => Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppTheme.accent(context),
            borderRadius: BorderRadius.circular(14),
            boxShadow: const [BoxShadow(blurRadius: 12, color: Color(0x33000000))],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(ic, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 200),
                child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      );

  Widget _docDrag(_Doc d, Widget child) => LongPressDraggable<_DragItem>(
        data: _DragItem(doc: d),
        maxSimultaneousDrags: _sel ? 0 : 1,
        feedback: _dragFeedback(d.name, Icons.description_rounded),
        childWhenDragging: Opacity(opacity: 0.35, child: child),
        child: child,
      );

  Widget _folderDrop(String f, Widget child) => DragTarget<_DragItem>(
        onWillAcceptWithDetails: (d) => _canDrop(d.data, f),
        onAcceptWithDetails: (d) => _dropOn(d.data, f),
        builder: (ctx, cand, rej) => LongPressDraggable<_DragItem>(
          data: _DragItem(folder: f),
          feedback: _dragFeedback(_lastOf(f), Icons.folder_rounded),
          childWhenDragging: Opacity(opacity: 0.35, child: child),
          child: Container(
            decoration: BoxDecoration(
              color: cand.isNotEmpty ? AppTheme.accentSoft(ctx) : null,
              borderRadius: BorderRadius.circular(14),
            ),
            child: child,
          ),
        ),
      );

  Future<void> _pickFolderColor(String f) async {""")

# --- yeniden adlandirmada simge de tasinsin
rep("        _fcol[newRel] = _fcol.remove(f)!;\n        await _saveColors();\n      }\n",
    "        _fcol[newRel] = _fcol.remove(f)!;\n        await _saveColors();\n      }\n      if (_ficon.containsKey(f)) {\n        _ficon[newRel] = _ficon.remove(f)!;\n        await _saveIcons();\n      }\n")

# --- uzun basma secimi yerine surukleme (secim: Sec dugmesi)
rep("      onLongPress: () => setState(() => _selSet.add(d.file.path)),\n", "", 2)

# --- menu: filtre + siralama
rep("for (final o in const ['Yeni', 'Eski', 'Ad', 'Boyut'])", "for (final o in const ['Yeni', 'Eski', 'Ad', 'Boyut', 'Tür'])")
rep("child: Text(o == 'Yeni' ? 'Tarih (en yeni)' : (o == 'Eski' ? 'Tarih (en eski)' : (o == 'Ad' ? 'Ad' : 'Boyut'))),",
    "child: Text(o == 'Yeni' ? 'Tarih (en yeni)' : (o == 'Eski' ? 'Tarih (en eski)' : (o == 'Ad' ? 'Ad' : (o == 'Boyut' ? 'Boyut' : 'Tür')))),")
rep("                    PopupMenuItem(value: 'Boyut', child: Text('Boyuta Göre')),\n",
    "                    PopupMenuItem(value: 'Boyut', child: Text('Boyuta Göre')),\n                    PopupMenuItem(value: 'Tür', child: Text('Türe Göre')),\n")
rep("(_sort == 'Ad' ? 'Ada Göre' : 'Boyuta Göre')), icon: Icons.swap_vert_rounded)",
    "(_sort == 'Ad' ? 'Ada Göre' : (_sort == 'Boyut' ? 'Boyuta Göre' : 'Türe Göre'))), icon: Icons.swap_vert_rounded)")
rep("    } else if (_sort == 'Eski') {\n      list.sort((a, b) => a.modified.compareTo(b.modified));\n    }",
    "    } else if (_sort == 'Eski') {\n      list.sort((a, b) => a.modified.compareTo(b.modified));\n    } else if (_sort == 'Tür') {\n      list.sort((a, b) {\n        final c = _extOf(a.name).compareTo(_extOf(b.name));\n        return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());\n      });\n    }")
rep("for (final f in _filters) CheckedPopupMenuItem<String>(value: 'f:$f', checked: _filter == f, child: Text(f)),",
    "for (final f in _filters) CheckedPopupMenuItem<String>(value: 'f:$f', checked: _filter == f, child: Text(f)),\n                    CheckedPopupMenuItem<String>(value: 'only:1', checked: _only == 1, child: const Text('Sadece belgeler')),\n                    CheckedPopupMenuItem<String>(value: 'only:2', checked: _only == 2, child: const Text('Sadece klasörler')),")
rep("                    } else if (v == 'favtop') {",
    "                    } else if (v.startsWith('only:')) {\n                      final n = int.tryParse(v.substring(5)) ?? 0;\n                      setState(() => _only = _only == n ? 0 : n);\n                    } else if (v == 'favtop') {")
rep("    final showFolders = _view == 0 && q.isEmpty && _filter == 'Tümü';\n    final subFolders = _folders.where((f) => _parentOf(f) == (_folder ?? '')).toList();",
    "    if (_only == 2) list = <_Doc>[];\n    final showFolders = _view == 0 && q.isEmpty && _filter == 'Tümü' && _only != 1;\n    final subFolders = _folders.where((f) => _parentOf(f) == (_folder ?? '')).toList();\n    if (_sort == 'Ad') subFolders.sort((a, b) => _lastOf(a).toLowerCase().compareTo(_lastOf(b).toLowerCase()));")
rep("            if (_loading)\n              const Padding(padding: EdgeInsets.only(top: 60), child: Center(child: CircularProgressIndicator()))",
    "            if (_only != 0)\n              Padding(\n                padding: const EdgeInsets.only(top: 10),\n                child: Align(\n                  alignment: Alignment.centerLeft,\n                  child: InputChip(label: Text(_only == 1 ? 'Sadece belgeler' : 'Sadece klasörler'), onDeleted: () => setState(() => _only = 0)),\n                ),\n              ),\n            if (_loading)\n              const Padding(padding: EdgeInsets.only(top: 60), child: Center(child: CircularProgressIndicator()))")

# --- klasor satiri: simge, menu, surukle-birak
rep("                    return FolderRow(\n                      color: _fcol[f] == null ? null : Color(_fcol[f]!),",
    "                    return _folderDrop(f, FolderRow(\n                      icon: _iconOf(f),\n                      color: _fcol[f] == null ? null : Color(_fcol[f]!),")
rep("                        } else if (v == 'color') {\n                          _pickFolderColor(f);",
    "                        } else if (v == 'icon') {\n                          _pickFolderIcon(f);\n                        } else if (v == 'color') {\n                          _pickFolderColor(f);")
rep("                          _renameFolder(f);\n                        }\n                      },\n                    );\n                  }),",
    "                          _renameFolder(f);\n                        }\n                      },\n                    ));\n                  }),")

# --- belge satirlari / kartlari surukleme
rep("for (final d in list) _gridCard(d, d.name.toLowerCase().endsWith('.pdf') && thumbs++ < 30),",
    "for (final d in list) _docDrag(d, _gridCard(d, d.name.toLowerCase().endsWith('.pdf') && thumbs++ < 30)),")
rep("                  _selWrap(\n                    d,\n                    DocumentRow(", "                  _docDrag(d, _selWrap(\n                    d,\n                    DocumentRow(")
rep("                      menuItems: () => _docItems(d),\n                    ),\n                  ),", "                      menuItems: () => _docItems(d),\n                    ),\n                  )),")

# --- ust klasore birakma (geri oku)
rep("                      child: Icon(Icons.arrow_back_rounded, color: txt, size: 26),",
    "                      child: DragTarget<_DragItem>(\n                        onWillAcceptWithDetails: (_) => true,\n                        onAcceptWithDetails: (dd) => _dropOn(dd.data, _parentOf(_folder ?? '')),\n                        builder: (c, cand, rej) => Icon(Icons.arrow_back_rounded, color: cand.isNotEmpty ? AppTheme.accent(context) : txt, size: 26),\n                      ),")

# ===== viewer_extras: katlanabilir cok seviyeli icindekiler
vb, rep2 = mk(load(sys.argv[2]))
rep = rep2
rep("    var marks = await ResumeStore.marks(path);\n    if (!context.mounted) return;",
    "    var marks = await ResumeStore.marks(path);\n    final collapsed = <int>{};\n    if (!context.mounted) return;")
rep("""                              : ListView(
                                  children: [
                                    for (final o in outline)
                                      ListTile(
                                        dense: true,
                                        contentPadding: EdgeInsets.only(
                                          left: 16.0 + o.$3 * 16,
                                          right: 16,
                                        ),
                                        title: Text(o.$1),
                                        trailing: o.$2 > 0 ? Text('${o.$2}') : null,
                                        onTap: o.$2 > 0
                                            ? () {
                                                Navigator.pop(ctx);
                                                go(o.$2);
                                              }
                                            : null,
                                      ),
                                  ],
                                ),""",
    """                              : ListView(
                                  children: _tocRows(outline, collapsed, ctx, go, () => setS(() {})),
                                ),""")
rep("  static Future<void> marks(", """  static List<Widget> _tocRows(
    List<(String, int, int)> outline,
    Set<int> collapsed,
    BuildContext ctx,
    void Function(int) go,
    VoidCallback refresh,
  ) {
    final rows = <Widget>[];
    var hideBelow = -1;
    for (var i = 0; i < outline.length; i++) {
      final o = outline[i];
      if (hideBelow >= 0) {
        if (o.$3 > hideBelow) continue;
        hideBelow = -1;
      }
      final hasKids = i + 1 < outline.length && outline[i + 1].$3 > o.$3;
      final closed = collapsed.contains(i);
      if (hasKids && closed) hideBelow = o.$3;
      rows.add(
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.only(left: 4.0 + o.$3 * 18, right: 16),
          leading: hasKids
              ? IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(closed ? Icons.chevron_right_rounded : Icons.expand_more_rounded),
                  onPressed: () {
                    if (closed) {
                      collapsed.remove(i);
                    } else {
                      collapsed.add(i);
                    }
                    refresh();
                  },
                )
              : const SizedBox(width: 40),
          title: Text(o.$1),
          trailing: o.$2 > 0 ? Text('${o.$2}') : null,
          onTap: o.$2 > 0
              ? () {
                  Navigator.pop(ctx);
                  go(o.$2);
                }
              : null,
        ),
      );
    }
    return rows;
  }

  static Future<void> marks(""")

if not ok:
    print('HATA: dosya yazilmadi')
    sys.exit(0)
open(sys.argv[3], 'w', encoding='utf-8').write(fb['s'])
open(sys.argv[4], 'w', encoding='utf-8').write(vb['s'])
print('OK')
