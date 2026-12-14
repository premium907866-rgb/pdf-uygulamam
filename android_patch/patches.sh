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

# --- Okuyucu: sayfa sayacina dokununca sayfaya git (Xodo)
apply('big_viewer.dart',[
("""        builder: (context, total, _) => Text(total > 0 ? 'Sayfa $page / $total' : 'Sayfa $page', style: st),""",
"""        builder: (context, total, _) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _menu('jump'),
          child: Text(total > 0 ? 'Sayfa $page / $total' : 'Sayfa $page', style: st),
        ),"""),
])

# --- Kalem cubugu: araclari gizle / goster (Notewise)
apply('pdf_pen_toolbar.dart',[
("  bool _sty = false;\n","  bool _sty = false;\n  Set<String> _hide = {};\n"),
("    _em = ((m['emode'] as num?) ?? 0).toInt().clamp(0, 2).toInt();\n",
 "    _em = ((m['emode'] as num?) ?? 0).toInt().clamp(0, 2).toInt();\n    final hd = m['hide'];\n    if (hd is List) _hide = hd.whereType<String>().toSet();\n"),
("        'emode': _em,\n","        'emode': _em,\n        'hide': _hide.toList(),\n"),
("""            child: Row(
              children: [
                _dockTab(penIcons[selectedPen], 'Kalem', call: penNames[selectedPen], panel: true),
                _dockTab(Icons.border_color, 'Fosforlu', panel: true),
                _dockTab(Icons.auto_fix_normal_rounded, 'Silgi', panel: true),
                _dockTab(Icons.category_outlined, 'Şekiller'),
                _dockTab(null, 'Seçim'),
                _dockTab(Icons.text_fields_rounded, 'Metin'),
                _dockTab(Icons.more_horiz_rounded, 'Diğer', active: false),
              ],
            ),""","""            child: GestureDetector(
              onLongPress: _editDock,
              child: Row(
                children: [
                  _dockTab(penIcons[selectedPen], 'Kalem', call: penNames[selectedPen], panel: true),
                  if (!_hide.contains('Fosforlu')) _dockTab(Icons.border_color, 'Fosforlu', panel: true),
                  if (!_hide.contains('Silgi')) _dockTab(Icons.auto_fix_normal_rounded, 'Silgi', panel: true),
                  if (!_hide.contains('Şekiller')) _dockTab(Icons.category_outlined, 'Şekiller'),
                  if (!_hide.contains('Seçim')) _dockTab(null, 'Seçim'),
                  if (!_hide.contains('Metin')) _dockTab(Icons.text_fields_rounded, 'Metin'),
                  _dockTab(Icons.more_horiz_rounded, 'Diğer', active: false),
                ],
              ),
            ),"""),
("  Widget _qDot(Color c, bool picked, VoidCallback tap) {","""  void _editDock() {
    const names = ['Fosforlu', 'Silgi', 'Şekiller', 'Seçim', 'Metin'];
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Text('Araç çubuğunu düzenle', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                child: Text('Göz simgesiyle araçları gizle veya göster.', style: TextStyle(fontSize: 12.5, color: AppTheme.sub(ctx))),
              ),
              for (final n in names)
                ListTile(
                  title: Text(n),
                  trailing: Icon(_hide.contains(n) ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: _hide.contains(n) ? AppTheme.sub(ctx) : AppTheme.accent(ctx)),
                  onTap: () {
                    set(() {});
                    setState(() {
                      if (_hide.contains(n)) {
                        _hide.remove(n);
                      } else {
                        _hide.add(n);
                      }
                    });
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

  Widget _qDot(Color c, bool picked, VoidCallback tap) {"""),
])

# --- Araclar: Son kullanilanlar (Xodo Actions)
apply('tools_hub.dart',[
("import 'package:flutter/material.dart';\n","import 'dart:convert';\nimport 'dart:io';\n\nimport 'package:flutter/material.dart';\nimport 'package:path_provider/path_provider.dart';\n"),
("""  String _q = '';
  bool _searching = false;

  @override
  void initState() {
    super.initState();
""","""  String _q = '';
  bool _searching = false;
  List<String> _recent = [];

  Future<File> _rf() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/tools_recent.json');
  }

  Future<void> _loadRecent() async {
    try {
      final f = await _rf();
      if (!await f.exists()) return;
      final j = jsonDecode(await f.readAsString());
      if (j is List && mounted) setState(() => _recent = j.whereType<String>().toList());
    } catch (_) {}
  }

  void _open(RegTool t) {
    final l = [t.label, ..._recent.where((e) => e != t.label)].take(4).toList();
    setState(() => _recent = l);
    _rf().then((f) => f.writeAsString(jsonEncode(l))).catchError((_) => File(''));
    t.onTap();
  }

  @override
  void initState() {
    super.initState();
    _loadRecent();
"""),
("        onTap: t.onTap,\n        child: Container(\n          padding: const EdgeInsets.all(12),","        onTap: () => _open(t),\n        child: Container(\n          padding: const EdgeInsets.all(12),"),
("""        if (byCat.isEmpty)
          Padding(""","""        if (q.isEmpty && _recent.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 18, bottom: 10),
            child: Row(
              children: [
                Icon(Icons.history_rounded, color: AppTheme.sub(context), size: 22),
                const SizedBox(width: 8),
                Text('Son kullanılanlar', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
              ],
            ),
          ),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.82,
            children: [
              for (final l in _recent)
                for (final t in all.where((e) => e.label == l).take(1))
                  _tile(_cats.firstWhere((c) => c.id == _catOf(t.label)), t),
            ],
          ),
        ],
        if (byCat.isEmpty)
          Padding("""),
])
PYEOF
echo yama tamam
