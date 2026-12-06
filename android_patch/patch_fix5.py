import os
import sys

L = sys.argv[1]


def edit(name, pairs, tag):
    p = os.path.join(L, name)
    try:
        s = open(p, encoding='utf-8').read()
    except Exception as e:
        print(tag, ': dosya yok', e)
        return
    for a, b in pairs:
        if s.count(a) != 1:
            print(tag, ': isaret yok ->', a[:70].replace('\n', ' '), s.count(a))
            return
    for a, b in pairs:
        s = s.replace(a, b)
    open(p, 'w', encoding='utf-8').write(s)
    print(tag, ': tamam')


edit('big_viewer.dart', [
    ("? s.color.withValues(alpha: 0.35)", "? s.color.withValues(alpha: s.color.a < 0.999 ? s.color.a : 0.35)"),
    ("(s.kind == 3 ? s.color.withValues(alpha: 0.88) : s.color)", "(s.kind == 3 ? s.color.withValues(alpha: s.color.a < 0.999 ? s.color.a : 0.88) : s.color)"),
    ("if (kind == 1) g.setTransparency(0.35);", "if (kind == 1) g.setTransparency(((argb >> 24) & 255) < 250 ? ((argb >> 24) & 255) / 255.0 : 0.35);"),
    ("if (kind == 3) g.setTransparency(0.88);", "if (kind == 3) g.setTransparency(((argb >> 24) & 255) < 250 ? ((argb >> 24) & 255) / 255.0 : 0.88);"),
    ("    if (v == 'jump') {\n      await _jumpDialog();",
     "    if (v == 'delete') {\n      final okDel = await showDialog<bool>(\n        context: context,\n        builder: (d) => AlertDialog(\n          title: Text('Sayfa ${_page.value} silinsin mi?'),\n          actions: [\n            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('İptal')),\n            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Sil')),\n          ],\n        ),\n      );\n      if (okDel != true) return;\n    }\n    if (v == 'jump') {\n      await _jumpDialog();"),
], 'fosforlu saydamlik + sayfa sil onayi')

edit('files_screen.dart', [
    ("    if (n != null && n.trim().isNotEmpty) {\n      if (d.name.toLowerCase().endsWith('.pdf')) {\n",
     "    if (n != null && n.trim().isNotEmpty) {\n      final before = _docs.map((x) => x.file.path).toSet();\n      final wasFav = _isFav(d);\n      if (d.name.toLowerCase().endsWith('.pdf')) {\n"),
    ("      }\n      await _load();\n    }\n  }\n\n  Future<void> _menu(_Doc d, String v) async {",
     "      }\n      await _load();\n      if (wasFav) {\n        final fresh = _docs.where((x) => !before.contains(x.file.path)).toList();\n        if (fresh.length == 1) {\n          _favs.remove(d.file.path);\n          _favs.remove(d.name);\n          _favs.add(fresh.first.file.path);\n          try {\n            await (await _favFile()).writeAsString(jsonEncode(_favs.toList()));\n          } catch (_) {}\n          if (mounted) setState(() {});\n        }\n      }\n    }\n  }\n\n  Future<void> _menu(_Doc d, String v) async {"),
], 'favori ad degisimi')
