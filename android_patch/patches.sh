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

apply('files_screen.dart',[
("  bool _grid = true;\n  bool _loading = true;\n","  bool _grid = true;\n  static bool _sFavTop = false;\n  bool _favTop = _sFavTop;\n  bool _loading = true;\n"),
("    final showFolders = _view == 0 && q.isEmpty && _filter == 'Tümü';",
 "    if (_favTop) {\n      final fv = list.where(_isFav).toList();\n      final rest = list.where((d) => !_isFav(d)).toList();\n      list = [...fv, ...rest];\n    }\n    final showFolders = _view == 0 && q.isEmpty && _filter == 'Tümü';"),
("                    const PopupMenuItem(value: 'refresh', child: Text('Yenile')),\n",
 "                    CheckedPopupMenuItem<String>(value: 'favtop', checked: _favTop, child: const Text('Favoriler üstte')),\n                    const PopupMenuItem(value: 'refresh', child: Text('Yenile')),\n"),
("                    } else if (v == 'trash') {",
 "                    } else if (v == 'favtop') {\n                      setState(() {\n                        _favTop = !_favTop;\n                        _sFavTop = _favTop;\n                      });\n                    } else if (v == 'trash') {"),
])
PYEOF
echo yama tamam
